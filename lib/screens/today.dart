import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:rest_for_more/screens/modes/mode_moment_detail.dart'
    show
        ModePalette,
        ModeScheduleChecklist,
        ModeScheduleSummaryTile,
        formatRemaining,
        openScheduleForm,
        confirmStopTimer;
import 'package:rest_for_more/services/timer_service.dart';

import '../localization/app_language.dart';
import '../models/mode_schedule.dart';
import '../models/mode_schedule_occurrence.dart';
import '../services/mode_schedule_service.dart';
import '../controllers/time_format_controller.dart';
import '../theme/app_spacing.dart';
import 'progress.dart' show TodayActivity;

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.6);

    return ListenableBuilder(
      listenable: Listenable.merge([modeScheduleService, timeFormatController]),
      builder: (context, _) {
        final now = DateTime.now();
        final date =
            '${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}';
        final schedules =
            modeScheduleService.schedulesForDay(now).where((schedule) {
              final start = DateTime(
                now.year,
                now.month,
                now.day,
                schedule.startTimeMinutes ~/ 60,
                schedule.startTimeMinutes % 60,
              );
              return start.isAfter(now) &&
                  modeScheduleService.occurrenceFor(
                        modeScheduleService.occurrenceKeyForDate(schedule, now),
                      ) ==
                      null;
            }).toList()..sort(
              (a, b) => a.startTimeMinutes.compareTo(b.startTimeMinutes),
            );
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.15)),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.gutter,
                    16,
                    AppSpacing.gutter,
                    24,
                  ),
                  children: [
                    MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: TextScaler.noScaling),
                      child: Text(
                        'Today',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      date,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: muted),
                    ),
                    const SizedBox(height: 20),
                    const _ActiveFocusCard(),
                    const TodayActivity(),
                    if (schedules.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text(
                        'Scheduled timers',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontSize: 24),
                      ),
                      const SizedBox(height: 12),
                      ...schedules.map(
                        (schedule) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _TodayScheduleTile(schedule: schedule),
                        ),
                      ),
                    ],
                    const _CompletedSchedules(),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TodayScheduleTile extends StatefulWidget {
  final ModeSchedule schedule;

  const _TodayScheduleTile({required this.schedule});

  @override
  State<_TodayScheduleTile> createState() => _TodayScheduleTileState();
}

class _TodayScheduleTileState extends State<_TodayScheduleTile> {
  Listenable? _router;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    _router = GoRouter.of(context).routerDelegate;
    _router!.addListener(_closeOverviewOnRouteChange);
  }

  @override
  void dispose() {
    _router?.removeListener(_closeOverviewOnRouteChange);
    super.dispose();
  }

  void _closeOverviewOnRouteChange() {
    if (!_sheetOpen || !mounted) return;
    _sheetOpen = false;
    Navigator.of(context).pop();
  }

  Future<void> _openDetails(BuildContext context) async {
    _sheetOpen = true;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _TodayScheduleDetails(schedule: widget.schedule),
    );
    _sheetOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    return ModeScheduleSummaryTile(
      schedule: widget.schedule,
      onTap: () => _openDetails(context),
    );
  }
}

class _ActiveFocusCard extends StatelessWidget {
  const _ActiveFocusCard();

  @override
  Widget build(BuildContext context) {
    final timer = FocusTimerService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([timer, modeScheduleService]),
      builder: (context, _) {
        if (!timer.timerStarted || timer.hasEnded) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        final palette = ModePalette.of(context);
        final occurrence = modeScheduleService.runningOccurrence;
        final progress = timer.selectedDuration.inMilliseconds == 0
            ? 0.0
            : (1 -
                      timer.remaining.inMilliseconds /
                          timer.selectedDuration.inMilliseconds)
                  .clamp(0.0, 1.0);
        final snapshot = occurrence == null
            ? null
            : _snapshotSchedule(occurrence);
        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: palette.card,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.t.modeName(
                  occurrence?.modeId.value ??
                      timer.activeModeId?.value ??
                      'focus',
                ),
                style: theme.textTheme.labelLarge,
              ),
              if (occurrence != null) ...[
                const SizedBox(height: 8),
                Text(
                  occurrence.scheduleName,
                  style: theme.textTheme.headlineMedium,
                ),
                Text(
                  '${_clock(occurrence.startedAt)} – ${_clock(occurrence.endedAt)}',
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    formatRemaining(timer.remaining),
                    style: theme.textTheme.headlineMedium,
                  ),
                  Text(
                    context.t.remainingLabel,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                valueColor: AlwaysStoppedAnimation(palette.primary),
                backgroundColor: palette.line,
                value: progress,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 6),
              Text(
                context.t.elapsedPercent((progress * 100).round()),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.primary,
                        foregroundColor: palette.onPrimary,
                      ),
                      onPressed: timer.isPaused
                          ? timer.resumeTimer
                          : timer.pauseTimer,
                      child: Text(
                        timer.isPaused ? context.t.resume : context.t.pause,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.primary,
                        side: BorderSide(color: palette.primary),
                      ),
                      onPressed: () => confirmStopTimer(context, timer),
                      child: Text(context.t.cancel),
                    ),
                  ),
                ],
              ),
              if (timer.isPaused)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(context.t.timerPaused),
                ),
              if (occurrence != null && snapshot != null) ...[
                if (occurrence.tasks.isNotEmpty &&
                    occurrence.tasks.every(
                      (task) => occurrence.completedTaskIds.contains(task.id),
                    ))
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(context.t.allTasksChecked),
                  ),
                const SizedBox(height: 12),
                ModeScheduleChecklist(
                  schedule: snapshot,
                  occurrenceKey: occurrence.key,
                ),
                TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    isScrollControlled: true,
                    builder: (_) => _TodayScheduleDetails(
                      schedule: snapshot,
                      occurrence: occurrence,
                    ),
                  ),
                  child: Text(context.t.yourChecklist),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

String _clock(DateTime date) => formatScheduleTime(
  TimeOfDay.fromDateTime(date),
  use24HourTime: timeFormatController.value,
);

ModeSchedule _snapshotSchedule(ModeScheduleOccurrence item) => ModeSchedule(
  id: item.scheduleId,
  name: item.scheduleName,
  modeId: item.modeId,
  weekdays: [item.startedAt.weekday],
  startTimeMinutes: item.startedAt.hour * 60 + item.startedAt.minute,
  endTimeMinutes: item.endedAt.hour * 60 + item.endedAt.minute,
  enabled: true,
  tasks: item.tasks,
);

class _CompletedSchedules extends StatefulWidget {
  const _CompletedSchedules();
  @override
  State<_CompletedSchedules> createState() => _CompletedSchedulesState();
}

class _CompletedSchedulesState extends State<_CompletedSchedules> {
  bool _showAll = false;
  @override
  Widget build(BuildContext context) {
    final items = modeScheduleService.completedOn(DateTime.now());
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.t.completedSchedules,
                  style: theme.textTheme.headlineMedium?.copyWith(fontSize: 24),
                ),
              ),
              Text('${items.length}'),
            ],
          ),
          const SizedBox(height: 8),
          Text(context.t.finishedToday, style: theme.textTheme.bodySmall),
          if (items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              margin: const EdgeInsets.only(top: 14),
              decoration: BoxDecoration(
                color: theme.cardTheme.color,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.t.noCompletedSchedules),
                  const SizedBox(height: 8),
                  Text(context.t.completedSchedulesHint),
                ],
              ),
            ),
          for (final item in items.take(_showAll ? items.length : 3))
            Padding(
              key: ValueKey(item.key),
              padding: const EdgeInsets.only(top: 12),
              child: Material(
                color: theme.scaffoldBackgroundColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: theme.dividerColor),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: Icon(
                    Icons.check_circle_outline,
                    color: theme.colorScheme.primary,
                  ),
                  title: Text(
                    item.scheduleName,
                    style: theme.textTheme.headlineSmall,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${context.t.modeName(item.modeId.value)} · ${context.t.finishedAt(_clock(item.completedAt!))}',
                      ),
                      Text(
                        '${_clock(item.startedAt)} – ${_clock(item.endedAt)}',
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.tasks.isEmpty
                            ? context.t.noChecklist
                            : context.t.tasksChecked(
                                item.completedTaskIds.length,
                                item.tasks.length,
                              ),
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    isScrollControlled: true,
                    builder: (_) => _CompletedScheduleDetails(occurrence: item),
                  ),
                ),
              ),
            ),
          if (items.length > 3)
            TextButton(
              onPressed: () => setState(() => _showAll = !_showAll),
              child: Text(
                _showAll
                    ? context.t.showLess
                    : context.t.showCompleted(items.length),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompletedScheduleDetails extends StatelessWidget {
  final ModeScheduleOccurrence occurrence;
  const _CompletedScheduleDetails({required this.occurrence});
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            occurrence.scheduleName,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(context.t.modeName(occurrence.modeId.value)),
          Text(
            '${_clock(occurrence.startedAt)} – ${_clock(occurrence.endedAt)}',
          ),
          Text(context.t.finishedAt(_clock(occurrence.completedAt!))),
          const SizedBox(height: 16),
          ModeScheduleChecklist(
            schedule: _snapshotSchedule(occurrence),
            occurrenceKey: occurrence.key,
            interactive: false,
            initiallyExpanded: true,
          ),
          const SizedBox(height: 14),
          Text(context.t.savedChecklistHint),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.t.close),
            ),
          ),
        ],
      ),
    ),
  );
}

class _TodayScheduleDetails extends StatelessWidget {
  final ModeSchedule schedule;
  final ModeScheduleOccurrence? occurrence;

  const _TodayScheduleDetails({required this.schedule, this.occurrence});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: modeScheduleService,
    builder: (context, _) => _buildDetails(context),
  );

  Widget _buildDetails(BuildContext context) {
    final schedule = occurrence == null
        ? modeScheduleService.schedules
                  .where((item) => item.id == this.schedule.id)
                  .firstOrNull ??
              this.schedule
        : this.schedule;
    final theme = Theme.of(context);
    final start = TimeOfDay(
      hour: schedule.startTimeMinutes ~/ 60,
      minute: schedule.startTimeMinutes % 60,
    );
    final end = TimeOfDay(
      hour: schedule.endTimeMinutes ~/ 60,
      minute: schedule.endTimeMinutes % 60,
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(schedule.name, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              context.t.modeName(schedule.modeId.value),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: Text(
                '${formatScheduleTime(start, use24HourTime: timeFormatController.value)} - '
                '${formatScheduleTime(end, use24HourTime: timeFormatController.value)}',
                style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
              ),
            ),
            const Divider(),
            const SizedBox(height: 12),
            ModeScheduleChecklist(
              schedule: schedule,
              initiallyExpanded: true,
              occurrenceKey:
                  occurrence?.key ??
                  modeScheduleService.activeOccurrenceKey(
                    schedule,
                    DateTime.now(),
                  ) ??
                  modeScheduleService.occurrenceKeyForDate(
                    schedule,
                    DateTime.now(),
                  ),
              interactive:
                  modeScheduleService.runningOccurrence?.scheduleId ==
                  schedule.id,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                final current = modeScheduleService.schedules
                    .where((item) => item.id == schedule.id)
                    .firstOrNull;
                if (current == null) return;
                await openScheduleForm(
                  context,
                  current.modeId,
                  existingSchedule: current,
                  tasksOnly: true,
                );
              },
              child: Text(context.t.editTasks),
            ),
            if (occurrence != null) Text(context.t.futureTasksHint),
            const SizedBox(height: 12),
            Text(
              schedule.repeatWeekly
                  ? '${context.t.repeatWeekly}: ${_weekdayNames(context, schedule)}'
                  : '${context.t.chosenCalendarDates}: ${_dateNames(context, schedule)}',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  String _weekdayNames(BuildContext context, ModeSchedule schedule) {
    return schedule.weekdays
        .map((weekday) => context.t.weekdayShort[weekday - 1])
        .join(', ');
  }

  String _dateNames(BuildContext context, ModeSchedule schedule) {
    final grouped = <String, List<int>>{};

    for (final value in schedule.dates) {
      final parts = value.split('-');
      if (parts.length != 3) continue;

      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      final day = int.tryParse(parts[2]);
      if (year == null || month == null || day == null) continue;

      final key = '$year-$month';
      grouped.putIfAbsent(key, () => []).add(day);
    }

    final groups = grouped.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return groups
        .map((entry) {
          final parts = entry.key.split('-');
          final year = int.parse(parts[0]);
          final month = int.parse(parts[1]);
          final days = [...entry.value]..sort();
          return '${days.join(', ')} ${context.t.monthsShort[month - 1]} $year';
        })
        .join(' • ');
  }
}
