import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rest_for_more/models/mode_schedule.dart';
import 'package:rest_for_more/models/mode_task.dart';
import 'package:rest_for_more/models/mode_schedule_occurrence.dart';
import 'package:rest_for_more/services/mode_schedule_service.dart';
import 'package:rest_for_more/services/timer_service.dart';

void main() {
  const task = ModeTask(
    id: 'a',
    title: 'Read',
    durationMinutes: 7,
    isPreset: false,
  );
  const schedule = ModeSchedule(
    id: 's',
    name: 'Reading',
    modeId: ModeId.reading,
    weekdays: [1],
    startTimeMinutes: 600,
    endTimeMinutes: 630,
    enabled: true,
    tasks: [task],
  );
  final timer = FocusTimerService.instance;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    timer.cancelTimer();
    await Future<void>.delayed(Duration.zero);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'checking all tasks never finishes a timer; cancelling stays out of completed history',
    (tester) async {
      final service = ModeScheduleService();
      final now = DateTime.now();
      final item = service.ensureOccurrence(
        schedule,
        now,
        now.add(const Duration(minutes: 30)),
      )!;
      timer.startWithDuration(const Duration(minutes: 30));
      service.attachTimer(item.key);
      await service.setTaskCompleted(
        occurrenceKey: item.key,
        taskId: 'a',
        completed: true,
      );
      expect(service.occurrenceFor(item.key)!.completedAt, isNull);
      expect(service.completedOn(now), isEmpty);
      timer.pauseTimer();
      expect(service.runningOccurrenceKey, item.key);
      timer.resumeTimer();
      timer.cancelTimer();
      expect(service.occurrenceFor(item.key)!.status, 'cancelled');
      expect(service.completedOn(now), isEmpty);
      service.dispose();
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'timer finish persists incomplete snapshot and history survives schedule deletion and reload',
    (tester) async {
      final service = ModeScheduleService();
      final now = DateTime.now();
      final item = service.ensureOccurrence(
        schedule,
        now,
        now.add(const Duration(minutes: 30)),
      )!;
      timer.startWithDuration(const Duration(minutes: 30));
      service.attachTimer(item.key);
      unawaited(timer.finishTimer());
      await tester.pump();
      expect(service.completedOn(now).single.completedTaskIds, isEmpty);
      expect(service.completedOn(now).single.tasks.single.durationMinutes, 7);
      await service.setTaskCompleted(
        occurrenceKey: item.key,
        taskId: 'a',
        completed: true,
      );
      expect(service.completedOn(now).single.completedTaskIds, isEmpty);
      await service.deleteSchedule('s');
      final reloaded = ModeScheduleService();
      await reloaded.load();
      expect(reloaded.completedOn(now).single.scheduleName, 'Reading');
      expect(reloaded.completedOn(now).single.tasks.single.title, 'Read');
      await tester.pump(const Duration(seconds: 5));
      reloaded.dispose();
      service.dispose();
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('a previous completion cannot stop the next timer', (
    tester,
  ) async {
    timer.startWithDuration(const Duration(minutes: 1));
    unawaited(timer.finishTimer());
    timer.startWithDuration(const Duration(minutes: 30));
    await tester.pump(const Duration(seconds: 5));
    expect(timer.isRunning, isTrue);
    expect(timer.hasEnded, isFalse);
    timer.cancelTimer();
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'legacy timestamps cannot be mistaken for verified timer completion',
    () {
      final now = DateTime.now();
      final encoded = ModeScheduleOccurrence(
        key: 'legacy',
        scheduleId: 's',
        modeId: ModeId.reading,
        scheduleName: 'Reading',
        startedAt: now,
        endedAt: now,
        tasks: [task],
        completedAt: now,
      ).toJson()..remove('status');
      expect(ModeScheduleOccurrence.fromJson(encoded).status, 'legacy');
    },
  );
}
