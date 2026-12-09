import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rest_for_more/models/mode_schedule.dart';
import 'package:rest_for_more/models/mode_task.dart';
import 'package:rest_for_more/screens/modes/mode_moment_detail.dart';

void main() {
  const schedule = ModeSchedule(
    id: 'edit',
    name: 'Morning tasks',
    modeId: ModeId.morning,
    weekdays: [1, 2],
    startTimeMinutes: 360,
    endTimeMinutes: 420,
    enabled: true,
    tasks: [
      ModeTask(
        id: 'first',
        title: 'Shower',
        durationMinutes: 20,
        isPreset: false,
      ),
      ModeTask(
        id: 'second',
        title: 'Breakfast',
        durationMinutes: 7,
        isPreset: false,
      ),
    ],
  );
  testWidgets(
    'schedule tasks reorder with long press and use the shared wheel for custom minutes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(430, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => openScheduleForm(
                  context,
                  ModeId.morning,
                  existingSchedule: schedule,
                  tasksOnly: true,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Edit tasks'), findsOneWidget);
      expect(
        find.text('Hold and drag a task to reorder. Tap to edit.'),
        findsOneWidget,
      );
      final before = tester.getTopLeft(find.text('Shower')).dy;
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Shower')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveBy(const Offset(0, 150));
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Shower')).dy, greaterThan(before));
      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 minutes'));
      await tester.pumpAndSettle();
      expect(find.text('Scroll to adjust the time'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      expect(find.textContaining('Save task · 7 minutes'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down).last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Save task · 8 minutes'), findsOneWidget);
      await tester.tap(find.textContaining('Save task · 8 minutes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save task').last);
      await tester.pumpAndSettle();
      expect(find.text('Estimate: 8 minutes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets('checklist expands and stays read-only in $brightness', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: ModeScheduleChecklist(
              schedule: schedule,
              occurrenceKey: 'preview-$brightness',
              interactive: false,
            ),
          ),
        ),
      );
      expect(find.text('Shower'), findsNothing);
      await tester.tap(find.text('Your checklist'));
      await tester.pumpAndSettle();
      expect(find.text('Shower'), findsOneWidget);
      expect(
        tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .every((tile) => tile.onChanged == null),
        isTrue,
      );
      await tester.tap(find.text('Your checklist'));
      await tester.pumpAndSettle();
      expect(find.text('Shower'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('task duration cannot exceed schedule but can equal it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(430, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final limited = schedule.copyWith(
      endTimeMinutes: 367,
      tasks: [schedule.tasks.last],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openScheduleForm(
                context,
                ModeId.morning,
                existingSchedule: limited,
                tasksOnly: true,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();
    const hint =
        'A task cannot be longer than its schedule (maximum 7 minutes).';
    expect(find.text(hint), findsOneWidget);
    await tester.tap(find.text('7 minutes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down).last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Save task · 8 minutes'));
    await tester.pumpAndSettle();
    expect(find.text('Scroll to adjust the time'), findsOneWidget);
    expect(find.text(hint).hitTestable(), findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up).last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Save task · 7 minutes'));
    await tester.pumpAndSettle();
    expect(find.text('Scroll to adjust the time'), findsNothing);
    await tester.tap(find.text('Save task'));
    await tester.pumpAndSettle();
    expect(find.text('Estimate: 7 minutes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
