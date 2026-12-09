import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rest_for_more/models/mode_schedule.dart';
import 'package:rest_for_more/services/timer_service.dart';
import 'package:rest_for_more/services/focus_history_service.dart';
import 'package:rest_for_more/screens/modes/mode_moment_detail.dart';

void main() {
  final timer = FocusTimerService.instance;

  testWidgets(
    'resumed history from main retains accumulated progress and replaces its original entry',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await focusHistoryService.record(
        seconds: 30,
        completed: false,
        plannedSeconds: 120,
      );
      final before = focusHistoryService.sessions.single;
      timer.startWithDuration(
        const Duration(seconds: 90),
        modeId: ModeId.reading,
        continuing: before,
      );
      timer.pauseTimer();
      timer.remaining = const Duration(seconds: 70);
      timer.cancelTimer();
      await tester.pump();
      final stopped = focusHistoryService.sessions.single;
      expect(stopped.seconds, 50);
      expect(stopped.plannedSeconds, 120);
      expect(stopped.canResume, isTrue);
      timer.startWithDuration(
        Duration(seconds: stopped.remainingSeconds),
        modeId: ModeId.reading,
        continuing: stopped,
      );
      unawaited(timer.finishTimer());
      await tester.pump();
      expect(focusHistoryService.sessions, hasLength(1));
      expect(focusHistoryService.sessions.single.seconds, 120);
      expect(focusHistoryService.sessions.single.completed, isTrue);
      timer.startWithDuration(
        const Duration(minutes: 10),
        modeId: ModeId.evening,
      );
      await tester.pump(const Duration(seconds: 5));
      expect(timer.isRunning, isTrue);
      expect(timer.activeModeId, ModeId.evening);
      timer.cancelTimer();
      await tester.pump();
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'shared Today and Modes stop confirmation keeps main cooldown and keep-going behavior',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      timer.startWithDuration(
        const Duration(minutes: 10),
        modeId: ModeId.reading,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => confirmStopTimer(context, timer),
                child: const Text('Cancel timer'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Cancel timer'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Stop in 5'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Keep going'));
      await tester.pumpAndSettle();
      expect(timer.isRunning, isTrue);
      expect(timer.activeModeId, ModeId.reading);
      await tester.tap(find.text('Cancel timer'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Stop'))
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      expect(timer.timerStarted, isFalse);
      expect(timer.activeModeId, isNull);
      await tester.pump();
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
