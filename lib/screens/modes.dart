import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../localization/app_language.dart';
import '../models/mode_schedule.dart';
import '../services/timer_service.dart';
import '../theme/app_card.dart';
import '../theme/app_spacing.dart';
import 'modes/mode_moment_detail.dart' show formatRemaining;

class ModesScreen extends StatelessWidget {
  const ModesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.t;
    final timer = FocusTimerService.instance;

    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        // Only one mode can run at a time. The running one is highlighted and
        // the others show that they are waiting.
        final running = timer.timerStarted ? timer.activeModeId : null;

        Widget tile(ModeId mode, IconData icon, String label, String description) {
          final isRunning = running == mode;
          final isWaiting = running != null && running != mode;

          return _ModeTile(
            icon: icon,
            label: label,
            description: isRunning
                ? (timer.isPaused
                      ? t.pause
                      : t.timeLeftShort(formatRemaining(timer.remaining)))
                : (isWaiting ? t.anotherModeRunning : description),
            running: isRunning,
            waiting: isWaiting,
            onTap: () => context.go('/modes/${mode.value}'),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.modes, style: theme.textTheme.headlineMedium),

                const SizedBox(height: 24),

                tile(ModeId.focus, Icons.work_outline, t.focus, t.focusDescription),

                const SizedBox(height: 12),

                tile(ModeId.reading, Icons.menu_book_outlined, t.reading,
                    t.readingDescription),

                const SizedBox(height: 12),

                tile(ModeId.evening, Icons.wb_twilight_outlined, t.evening,
                    t.eveningDescription),

                const SizedBox(height: 12),

                tile(ModeId.morning, Icons.wb_sunny_outlined, t.morning,
                    t.morningDescription),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ModeTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final bool running;
  final bool waiting;
  final VoidCallback? onTap;

  const _ModeTile({
    required this.icon,
    required this.label,
    required this.description,
    this.running = false,
    this.waiting = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    final decoration = appCardDecoration(context);

    return Opacity(
      opacity: waiting ? 0.55 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(appCardRadius),
        splashFactory: NoSplash.splashFactory,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: running
              ? decoration.copyWith(
                  border: Border.all(color: primary, width: 1.5),
                )
              : decoration,
          child: Row(
            children: [
              Container(
                height: 46,
                width: 46,
                decoration: BoxDecoration(
                  color: running
                      ? primary
                      : primary.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: running ? theme.colorScheme.onPrimary : primary,
                ),
              ),

              const SizedBox(width: 16),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22)),

                    const SizedBox(height: 4),

                    Text(
                      description,
                      style: running
                          ? theme.textTheme.bodySmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w600,
                            )
                          : theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              Icon(
                running ? Icons.timer_outlined : Icons.keyboard_arrow_right,
                color: running
                    ? primary
                    : theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
