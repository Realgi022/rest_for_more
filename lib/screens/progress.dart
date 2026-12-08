import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../localization/app_language.dart';
import '../services/plan_service.dart';
import '../services/timer_service.dart';
import '../widgets/busy_notice.dart';
import '../theme/app_card.dart';

import '../models/moment_session.dart';
import '../models/plan_day.dart';
import '../models/plan_data.dart';
import '../data/repository/plan_repository.dart';
import '../data/repository/moment_repository.dart';

const _icons = <String, IconData>{
  'Reading': Icons.menu_book_outlined,
  'Walking': Icons.directions_walk,
  'Music': Icons.headphones_outlined,
  'Cooking': Icons.soup_kitchen_outlined,
  'Exercise': Icons.fitness_center,
  'Creative activities': Icons.palette_outlined,
  'Relaxing': Icons.weekend_outlined,
  'Spending time with others': Icons.people_outline,
};

const _boxName = 'RestNest';

/// Verandert telkens als het plan of het lopende moment wijzigt (start,
/// pauze, hervatten, klaar), zodat Today, Progress en elk open
/// moment-scherm elkaar bijwerken.
final ValueNotifier<int> _planTick = ValueNotifier<int>(0);
void _planChanged() => _planTick.value++;

// Pauze blijft bewaard (ook als je het moment-scherm verlaat of de app sluit)
DateTime? _momentPausedAt;
DateTime _now() => _momentPausedAt ?? DateTime.now();

Future<MomentSession?> _activeMoment() async {
  try {
    final m = await PlanService.activeMoment();

    if (m == null) {
      _momentPausedAt = null;
      await MomentRepository.savePausedAt(null);
      return null;
    }

    _momentPausedAt = await MomentRepository.loadPausedAt();
    return m;
  } catch (e, st) {
    // Bozuk eski kayıt: hatayı yaz, kaydı temizle, uygulama açılsın
    debugPrint('MOMENT ERROR: $e\n$st');
    try {
      await PlanService.clearMoment();
      await MomentRepository.savePausedAt(null);
    } catch (_) {}
    _momentPausedAt = null;
    return null;
  }
}

/// Asks before wiping the finished plan, then starts again at day 1.
/// Returns true when a new plan was started.
Future<bool> _confirmAndRestartPlan(BuildContext context) async {
  final t = context.t;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.startNewPlanTitle),
      content: Text(t.startNewPlanMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(t.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(t.start),
        ),
      ],
    ),
  );
  if (ok != true) return false;

  await PlanService.reset();
  await PlanRepository.clearPartialMinutes();
  await PlanService.markIntroSeen();
  return true;
}

Future<void> _setPaused(DateTime? at) async {
  _momentPausedAt = at;
  await MomentRepository.savePausedAt(at);
}

Future<void> _clearMoment() async {
  await PlanService.clearMoment();
  await _setPaused(null);
}

/// Minuten die vandaag al gedaan zijn maar het doel nog niet bereiken.
Future<int> _partialMin(int day) {
  return PlanRepository.loadPartialMinutes(day);
}

/// Verwerkt een afgeronde of gestopte sessie. De dag telt pas als voltooid
/// wanneer het doel (bv. 45 min) bereikt is; anders blijven de minuten bewaard
/// en kan je later doorgaan. Geeft true terug als de dag voltooid is.
Future<bool> _applySession(PlanDay planDay, int sessionMin, int goal) async {
  final total =
      await PlanRepository.loadPartialMinutes(planDay.day) + sessionMin;

  if (total >= goal) {
    await PlanService.completeStep(planDay, minutes: goal);
    await PlanRepository.savePartialMinutes(planDay.day, 0);
    return true;
  }

  await PlanRepository.savePartialMinutes(planDay.day, total);
  return false;
}

/// Verwerkt het resultaat van het moment-scherm precies één keer, ook als
/// twee moment-schermen (Today en Progress) tegelijk zijn afgelopen.
Future<void> _applyMomentResult(PlanDay day, int? result, int goal) async {
  if (result == null) return;
  final fresh = await PlanService.load();
  if (!fresh.completed.contains(day.day)) {
    await _applySession(day, result, goal);
  }
  await _clearMoment();
}

String _mmss(Duration d) {
  if (d.isNegative) d = Duration.zero;
  final m = d.inMinutes.toString().padLeft(2, '0');
  final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$sec';
}

IconData _iconFor(String category) => _icons[category] ?? Icons.spa_outlined;

String _momentTitle(BuildContext context, PlanDay day, int minutes) =>
    context.t.phoneFreeMomentTitle(minutes, day.category);

/// Figma paleti, açık ve koyu temaya göre.
class _Pal {
  final Color card, hero, primary, onPrimary, text, muted, line;
  const _Pal(
    this.card,
    this.hero,
    this.primary,
    this.onPrimary,
    this.text,
    this.muted,
    this.line,
  );

  static _Pal of(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    if (dark) {
      // Koyu temada kartlar zeminle aynı renge düşmesin diye
      // sayfanın arka planına beyaz karıştırarak türetilir.
      final bg = theme.scaffoldBackgroundColor;
      Color lift(double a) =>
          Color.alphaBlend(Colors.white.withValues(alpha: a), bg);
      return _Pal(
        lift(0.10), // kart
        lift(0.17), // görsel alanı
        const Color(0xFFD8B79B), // vurgu
        const Color(0xFF2A1F19),
        const Color(0xFFF3EDE4),
        const Color(0xFFBDA999),
        lift(0.26), // çizgi
      );
    }
    return const _Pal(
      Color(0xFFEBE6DA),
      Color(0xFFF4F0E7),
      Color(0xFF7B563D),
      Colors.white,
      Color(0xFF4E3B31),
      Color(0xFF8E7B6C),
      Color(0xFFD9D0BF),
    );
  }
}

TextStyle _sans(
  BuildContext c,
  double size, {
  Color? color,
  FontWeight? w,
  double? h,
  double? ls,
}) {
  final base = Theme.of(c).textTheme.bodyMedium ?? const TextStyle();
  return base.copyWith(
    fontSize: size,
    color: color,
    fontWeight: w,
    height: h,
    letterSpacing: ls,
  );
}

TextStyle _serif(BuildContext c, double size, {Color? color}) {
  final base = Theme.of(c).textTheme.headlineMedium ?? const TextStyle();
  return base.copyWith(fontSize: size, color: color, height: 1.15);
}

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  PlanData? _plan;
  bool _introSeen = true;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _planTick.addListener(_onTick);
    _load();
  }

  void _onTick() {
    if (mounted) _load();
  }

  MomentSession? _active;
  Timer? _ticker;
  int _partial = 0;

  Future<void> _load() async {
    var plan = await PlanService.load();
    final seen = await PlanService.introSeen();
    var active = await _activeMoment();

    if (active != null && !_now().isBefore(active.end)) {
      if (!plan.completed.contains(active.day)) {
        await _applySession(
          plan.days[active.day - 1],
          active.minutes,
          plan.minutesFor(active.day),
        );
      }
      await _clearMoment();
      active = null;
      plan = await PlanService.load();
    }
    final partial = await _partialMin(plan.currentDay);

    if (!mounted) return;
    setState(() {
      _plan = plan;
      _introSeen = seen;
      _active = active;
      _partial = partial;
      if (_selected == null || _selected! > plan.total) {
        _selected = plan.currentDay;
      }
    });
    _syncTicker();
  }

  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (_active == null) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final a = _active;
      if (a != null && !_now().isBefore(a.end)) {
        _load();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _planTick.removeListener(_onTick);
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _openMoment(PlanData plan, PlanDay day) async {
    final running = _active != null && _active!.day == day.day ? _active : null;
    // Only one timer at a time: a running mode timer blocks a new daily step.
    if (running == null && FocusTimerService.instance.timerStarted) {
      await showBusyNotice(context, message: context.t.timerBusyByMode);
      return;
    }
    final goal = plan.minutesFor(day.day);
    final before = await _partialMin(day.day);
    final minutes = running?.minutes ?? (goal - before).clamp(1, goal).toInt();
    if (!mounted) return;
    final result = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => _MomentScreen(
          dayNumber: day.day,
          minutes: minutes,
          title: _momentTitle(context, day, goal),
          description: context.t.planStepText(day.step.description),
          timeOfDay: plan.timeOfDay,
          resume: running,
        ),
      ),
    );
    await _applyMomentResult(day, result, goal);
    // Geri gidildiyse sayaç arka planda devam eder, burada yeniden okunur
    await _load();
    _planChanged();
  }

  void _openCalendar(PlanData plan, _Pal pal) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (ctx) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ctx.t.yourDayPlanTitle(plan.total),
                style: _serif(ctx, 26, color: pal.text),
              ),
              const SizedBox(height: 4),
              Text(
                ctx.t.daysCompleted(plan.completed.length, plan.total),
                style: _sans(ctx, 12, color: pal.muted),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: pal.card,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    const gap = 8.0;
                    final tileW = (box.maxWidth - gap * 6) / 7;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (var d = 1; d <= plan.total; d++)
                          GestureDetector(
                            onTap: () {
                              Navigator.pop(ctx);
                              setState(() => _selected = d);
                            },
                            child: Container(
                              width: tileW,
                              height: 52,
                              decoration: BoxDecoration(
                                color: plan.completed.contains(d)
                                    ? pal.primary
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: d == plan.currentDay
                                      ? pal.primary
                                      : pal.line,
                                  width: 1.2,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$d',
                                    style: _serif(
                                      ctx,
                                      18,
                                      color: plan.completed.contains(d)
                                          ? pal.onPrimary
                                          : (d > plan.currentDay
                                                ? pal.muted
                                                : pal.text),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 12,
                                    child: plan.completed.contains(d)
                                        ? Icon(
                                            Icons.check,
                                            size: 11,
                                            color: pal.onPrimary,
                                          )
                                        : (d > plan.currentDay
                                              ? Icon(
                                                  Icons.lock_outline,
                                                  size: 10,
                                                  color: pal.muted,
                                                )
                                              : null),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: pal.card,
                  borderRadius: BorderRadius.circular(20),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _SheetAction(
                      icon: Icons.science_outlined,
                      label: ctx.t.demoProgress,
                      color: pal.muted,
                      onTap: () async {
                        Navigator.pop(ctx);
                        await PlanService.debugSeedProgress();
                        setState(() => _selected = null);
                        await _load();
                        _planChanged();
                      },
                    ),
                    Divider(height: 1, color: pal.line),
                    _SheetAction(
                      icon: Icons.restart_alt,
                      label: 'Restart plan: today is day 1',
                      color: pal.primary,
                      onTap: () async {
                        Navigator.pop(ctx);
                        // Plan opnieuw: vandaag is dag 1, alles gewist
                        await PlanService.reset();
                        await PlanRepository.clearPartialMinutes();
                        await PlanService.markIntroSeen();
                        setState(() => _selected = null);
                        await _load();
                        _planChanged();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    if (plan == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final pal = _Pal.of(context);

    final Widget body = !_introSeen
        ? _Intro(
            plan: plan,
            pal: pal,
            onGo: () async {
              await PlanService.markIntroSeen();
              await _load();
            },
          )
        : _journey(plan, pal);

    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: const TextScaler.linear(1.15)),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _journey(PlanData plan, _Pal pal) {
    final d = _selected ?? plan.currentDay;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        Row(
          children: [
            // Test için: başlığa uzun bas, bir sonraki güne geç
            GestureDetector(
              onLongPress: () async {
                await PlanService.debugNextDay();
                await _load();
                _planChanged();
              },
              // Diğer sayfaların başlıklarıyla aynı boyutta olsun
              child: MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.noScaling),
                child: Text(
                  context.t.progress,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              onPressed: () => _openCalendar(plan, pal),
              icon: Icon(Icons.calendar_month, color: pal.primary),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          context.t.yourDayPlanUpper(plan.total),
          style: _sans(
            context,
            11,
            color: pal.primary,
            w: FontWeight.w700,
            ls: 1,
          ),
        ),
        const SizedBox(height: 14),
        if (plan.isOver) ...[
          _PlanFinishedCard(
            pal: pal,
            plan: plan,
            showLookBack: true,
            onStartNew: () async {
              if (!await _confirmAndRestartPlan(context)) return;
              if (!mounted) return;
              setState(() => _selected = null);
              await _load();
              _planChanged();
            },
          ),
          const SizedBox(height: 22),
        ],
        _DayChips(
          plan: plan,
          pal: pal,
          selected: d,
          onSelect: (i) => setState(() => _selected = i),
        ),
        const SizedBox(height: 16),
        _dayCard(plan, d, pal),
        _history(plan, pal),
      ],
    );
  }

  Widget _history(PlanData plan, _Pal pal) {
    final done = plan.completed.toList()..sort();
    if (done.isEmpty) return const SizedBox.shrink();
    final t = context.t;
    final last = done.last;
    final lastDay = plan.days[last - 1];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 28),
        Text(t.completedMoments, style: _serif(context, 24, color: pal.text)),
        const SizedBox(height: 12),
        for (final d in done.reversed.take(5))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: pal.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(_iconFor(plan.days[d - 1].category), color: pal.primary),
                  const SizedBox(width: 14),
                  Text(
                    context.t.dayActivity(d, plan.days[d - 1].category),
                    style: _sans(context, 13, color: pal.text),
                  ),
                  const Spacer(),
                  Text(
                    context.t.shortDuration(
                      plan.minutesDone[d] ?? plan.minutesFor(d),
                    ),
                    style: _sans(context, 11, color: pal.muted),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(t.stepCompleted, style: _serif(context, 24, color: pal.text)),
            const Spacer(),
            TextButton(
              onPressed: () => context.push('/progress/all-steps'),
              style: TextButton.styleFrom(foregroundColor: pal.primary),
              child: Text(t.seeAllSteps),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconFor(lastDay.category), color: pal.primary),
                  const SizedBox(width: 14),
                  Text(
                    t.todaysStep,
                    style: _sans(context, 13, color: pal.text),
                  ),
                  const Spacer(),
                  Text(
                    context.t.dayNumber(last),
                    style: _sans(context, 11, color: pal.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.t.planStepText(lastDay.step.title),
                style: _sans(context, 13, color: pal.text, w: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                context.t.planStepText(lastDay.step.description),
                style: _sans(context, 12, color: pal.muted, h: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayCard(PlanData plan, int d, _Pal pal) {
    final day = plan.days[d - 1];
    final minutes = plan.minutesFor(d);
    final done = plan.completed.contains(d);

    if (d > plan.currentDay) {
      return _FutureCard(
        day: day,
        minutes: minutes,
        pal: pal,
        daysAway: d - plan.currentDay,
      );
    }
    if (d == plan.currentDay && !plan.isOver) {
      if (done) {
        return _CompleteCard(
          pal: pal,
          day: d,
          minutes: plan.minutesDone[d] ?? minutes,
          next: d < plan.total ? plan.days[d] : null,
          nextNumber: d + 1,
          onNext: () => setState(() => _selected = d + 1),
        );
      }
      return _TodayCard(
        pal: pal,
        day: day,
        minutes: minutes,
        timeOfDay: plan.timeOfDay,
        active: _active != null && _active!.day == d ? _active : null,
        partialMin: _partial,
        onStart: () => _openMoment(plan, day),
        onGoal: (m) async {
          if (_active != null) return; // sayaç çalışırken hedef değişmez
          await PlanService.setGoal(d, m);
          await _load();
          _planChanged();
        },
      );
    }
    return _PastCard(
      day: day,
      minutes: plan.minutesDone[d] ?? minutes,
      pal: pal,
      done: done,
    );
  }
}

class _Intro extends StatelessWidget {
  final PlanData plan;
  final _Pal pal;
  final VoidCallback onGo;
  const _Intro({required this.plan, required this.pal, required this.onGo});

  @override
  Widget build(BuildContext context) {
    final chips =
        (plan.interests.isEmpty
                ? ['Reading', 'Walking', 'Relaxing']
                : plan.interests)
            .take(3)
            .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      children: [
        const SizedBox(height: 12),
        Text(
          context.t.yourDayPlanTitle(plan.total),
          style: _serif(context, 34, color: pal.text),
        ),
        const SizedBox(height: 12),
        Text(
          context.t.introDailyStepBody,
          style: _sans(context, 13, color: pal.muted, h: 1.5),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: pal.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${plan.total}',
                          style: _serif(context, 22, color: pal.onPrimary),
                        ),
                        Text(
                          context.t.daysUpper,
                          style: _sans(
                            context,
                            8,
                            color: pal.onPrimary,
                            w: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t.oneStepAtATime,
                          style: _serif(context, 20, color: pal.text),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          context.t.introThoughtfulMoments,
                          style: _sans(context, 11, color: pal.muted, h: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (var i = 0; i < chips.length; i++) ...[
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          color: pal.hero,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              _iconFor(chips[i]),
                              size: 22,
                              color: pal.primary,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.t.categoryShort(chips[i]),
                              style: _sans(
                                context,
                                11,
                                color: pal.text,
                                w: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (i < chips.length - 1) const SizedBox(width: 10),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Icon(Icons.favorite_border, size: 16, color: pal.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.t.introNoPressure,
                style: _sans(context, 11, color: pal.muted, h: 1.4),
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        _PrimaryButton(
          pal: pal,
          label: context.t.letsGo,
          icon: Icons.arrow_forward,
          onTap: onGo,
        ),
      ],
    );
  }
}

class _DayChips extends StatefulWidget {
  final PlanData plan;
  final _Pal pal;
  final int selected;
  final ValueChanged<int> onSelect;
  const _DayChips({
    required this.plan,
    required this.pal,
    required this.selected,
    required this.onSelect,
  });

  @override
  State<_DayChips> createState() => _DayChipsState();
}

class _DayChipsState extends State<_DayChips> {
  static const double _chipW = 58;
  static const double _gap = 8;
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    // Na de eerste opbouw naar de gekozen dag scrollen (zonder animatie)
    WidgetsBinding.instance.addPostFrameCallback((_) => _centerSelected(false));
  }

  @override
  void didUpdateWidget(covariant _DayChips old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _centerSelected(true),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _centerSelected(bool animate) {
    if (!mounted || !_controller.hasClients) return;
    final pos = _controller.position;
    final target =
        (widget.selected - 1) * (_chipW + _gap) -
        (pos.viewportDimension / 2 - _chipW / 2);
    final offset = target.clamp(0.0, pos.maxScrollExtent).toDouble();
    if (animate) {
      _controller.animateTo(
        offset,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    } else {
      _controller.jumpTo(offset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final pal = widget.pal;
    final selected = widget.selected;
    final onSelect = widget.onSelect;
    return SizedBox(
      height: 74,
      child: Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            GestureBinding.instance.pointerSignalResolver.register(
              event,
              (_) {},
            );
          }
        },
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(
            context,
          ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
          child: ListView.separated(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            itemCount: plan.total,
            separatorBuilder: (_, _) => const SizedBox(width: _gap),
            itemBuilder: (context, i) {
              final d = i + 1;
              final isSel = d == selected;
              final isToday = d == plan.currentDay;
              final done = plan.completed.contains(d);
              final locked = d > plan.currentDay;
              // Vandaag is altijd bruin gevuld. Een andere gekozen dag krijgt
              // alleen een dikkere rand.
              final filled = isToday;
              return GestureDetector(
                onTap: () => onSelect(d),
                child: Opacity(
                  opacity: locked && !isSel ? 0.65 : 1,
                  child: Container(
                    width: _chipW,
                    decoration: BoxDecoration(
                      color: filled ? pal.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSel || isToday ? pal.primary : pal.line,
                        width: isSel && !isToday ? 2.4 : 1.2,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          isToday ? context.t.todayUpper : context.t.dayUpper,
                          style: _sans(
                            context,
                            8,
                            color: filled ? pal.onPrimary : pal.muted,
                            w: FontWeight.w700,
                            ls: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$d',
                          style: _serif(
                            context,
                            22,
                            color: filled ? pal.onPrimary : pal.text,
                          ),
                        ),
                        SizedBox(
                          height: 10,
                          child: done
                              ? Icon(
                                  Icons.check,
                                  size: 10,
                                  color: filled ? pal.onPrimary : pal.primary,
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final String category;
  final _Pal pal;
  final bool faded;
  const _Hero({required this.category, required this.pal, this.faded = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 150,
      width: double.infinity,
      color: pal.hero,
      alignment: Alignment.center,
      child: Opacity(
        opacity: faded ? 0.5 : 1,
        child: Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: pal.card.withAlpha(200),
            shape: BoxShape.circle,
            border: Border.all(color: pal.line),
          ),
          child: Icon(_iconFor(category), size: 32, color: pal.primary),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final IconData? icon;
  final _Pal pal;
  const _Tag({required this.text, required this.pal, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: pal.hero,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: pal.muted),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: _sans(
              context,
              9,
              color: pal.muted,
              w: FontWeight.w700,
              ls: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _Shell extends StatelessWidget {
  final _Pal pal;
  final List<Widget> children;
  const _Shell({required this.pal, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: pal.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final _Pal pal;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _PrimaryButton({
    required this.pal,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: pal.primary,
          foregroundColor: pal.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: _sans(
                context,
                13,
                color: pal.onPrimary,
                w: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 10),
            Icon(icon, size: 18),
          ],
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  final _Pal pal;
  final PlanDay day;
  final int minutes;
  final String timeOfDay;
  final MomentSession? active;
  final int partialMin;
  final VoidCallback onStart;
  final ValueChanged<int> onGoal;
  const _TodayCard({
    required this.pal,
    required this.day,
    required this.minutes,
    required this.timeOfDay,
    required this.onStart,
    required this.onGoal,
    this.partialMin = 0,
    this.active,
  });

  Future<void> _pickCustom(BuildContext context) async {
    final m = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (ctx) => _GoalSheet(pal: pal, minutes: minutes),
    );
    if (m != null) onGoal(m);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Shell(
          pal: pal,
          children: [
            _Hero(category: day.category, pal: pal),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        context.t.dayTodayUpper(day.day),
                        style: _sans(
                          context,
                          10,
                          color: pal.primary,
                          w: FontWeight.w700,
                          ls: 1,
                        ),
                      ),
                      const Spacer(),
                      Icon(Icons.timer_outlined, size: 14, color: pal.muted),
                      const SizedBox(width: 4),
                      Text(
                        context.t.shortDuration(minutes),
                        style: _sans(context, 11, color: pal.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _momentTitle(context, day, minutes),
                    style: _serif(context, 26, color: pal.text),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.t.planStepText(day.step.description),
                    style: _sans(context, 12, color: pal.muted, h: 1.5),
                  ),
                  const SizedBox(height: 18),
                  if (active != null) ...[
                    Row(
                      children: [
                        Icon(
                          _momentPausedAt != null
                              ? Icons.pause_circle_outline
                              : Icons.hourglass_bottom,
                          size: 16,
                          color: pal.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          context.t.inProgressLeft(
                            _mmss(active!.end.difference(_now())),
                          ),
                          style: _sans(
                            context,
                            12,
                            color: pal.primary,
                            w: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _PrimaryButton(
                      pal: pal,
                      label: context.t.openMoment,
                      icon: Icons.timer_outlined,
                      onTap: onStart,
                    ),
                  ] else ...[
                    if (partialMin > 0) ...[
                      Row(
                        children: [
                          Icon(Icons.timelapse, size: 16, color: pal.primary),
                          const SizedBox(width: 8),
                          Text(
                            '$partialMin of $minutes min done so far',
                            style: _sans(
                              context,
                              12,
                              color: pal.primary,
                              w: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    _PrimaryButton(
                      pal: pal,
                      label: partialMin > 0
                          ? "Continue today's session"
                          : context.t.startTodaysMoment,
                      icon: Icons.play_arrow_rounded,
                      onTap: onStart,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (active == null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: pal.card,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t.adjustTodaysGoal,
                  style: _sans(
                    context,
                    13,
                    color: pal.text,
                    w: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.t.chooseGoalToday,
                  style: _sans(context, 11, color: pal.muted),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final m in const [15, 30, 45]) ...[
                      Expanded(
                        child: GestureDetector(
                          onTap: () => onGoal(m),
                          child: Container(
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: m == minutes ? pal.primary : pal.hero,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              context.t.shortDuration(m),
                              style: _sans(
                                context,
                                12,
                                color: m == minutes ? pal.onPrimary : pal.text,
                                w: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (m != 45) const SizedBox(width: 8),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => _pickCustom(context),
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const [15, 30, 45].contains(minutes)
                          ? pal.hero
                          : pal.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.alarm,
                          size: 16,
                          color: const [15, 30, 45].contains(minutes)
                              ? pal.text
                              : pal.onPrimary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          const [15, 30, 45].contains(minutes)
                              ? context.t.setOwnTime
                              : context.t.yourCustomTime(
                                  context.t.shortDuration(minutes),
                                ),
                          style: _sans(
                            context,
                            12,
                            color: const [15, 30, 45].contains(minutes)
                                ? pal.text
                                : pal.onPrimary,
                            w: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          const SizedBox(height: 12),
          Text(
            'Wrong time? Open the moment and cancel it. The minutes you have done are kept.',
            textAlign: TextAlign.center,
            style: _sans(context, 11, color: pal.muted, h: 1.4),
          ),
        ],
      ],
    );
  }
}

class _SheetAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: _sans(context, 13, color: color, w: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalSheet extends StatefulWidget {
  final _Pal pal;
  final int minutes;
  const _GoalSheet({required this.pal, required this.minutes});

  static const int minMin = 15, maxMin = 180;

  @override
  State<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<_GoalSheet> {
  late int _total;

  @override
  void initState() {
    super.initState();
    _total = widget.minutes.clamp(_GoalSheet.minMin, _GoalSheet.maxMin).toInt();
  }

  void _change(int by) {
    setState(() {
      _total = (_total + by)
          .clamp(_GoalSheet.minMin, _GoalSheet.maxMin)
          .toInt();
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = widget.pal;
    final t = context.t;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.setOwnTime, style: _serif(context, 26, color: pal.text)),
            const SizedBox(height: 4),
            Text(
              t.customTimeRange,
              style: _sans(context, 12, color: pal.muted),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              decoration: BoxDecoration(
                color: pal.hero,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _GoalStepper(
                    text: (_total ~/ 60).toString().padLeft(2, '0'),
                    label: t.hours.toLowerCase(),
                    onStep: (by) => _change(by * 60),
                    canUp: _total + 60 <= _GoalSheet.maxMin,
                    canDown: _total - 60 >= _GoalSheet.minMin,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 52),
                    child: Text(
                      ':',
                      style: _serif(context, 34, color: pal.muted),
                    ),
                  ),
                  _GoalStepper(
                    text: (_total % 60).toString().padLeft(2, '0'),
                    label: t.minutesLabel.toLowerCase(),
                    onStep: (by) => _change(by * 5),
                    canUp: _total + 5 <= _GoalSheet.maxMin,
                    canDown: _total - 5 >= _GoalSheet.minMin,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(foregroundColor: pal.muted),
                    onPressed: () => Navigator.pop(context),
                    child: Text(t.cancel),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _PrimaryButton(
                    pal: pal,
                    label: t.saveDuration(t.shortDuration(_total)),
                    icon: Icons.check,
                    onTap: () => Navigator.pop(context, _total),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Getal met pijltjes erboven en eronder, zoals op het Focus-scherm.
/// Tikken op een pijltje of omhoog/omlaag slepen op het getal verandert de waarde.
class _GoalStepper extends StatefulWidget {
  final String text, label;
  final ValueChanged<int> onStep;
  final bool canUp, canDown;
  const _GoalStepper({
    required this.text,
    required this.label,
    required this.onStep,
    required this.canUp,
    required this.canDown,
  });

  @override
  State<_GoalStepper> createState() => _GoalStepperState();
}

class _GoalStepperState extends State<_GoalStepper> {
  static const double _stepPx = 22;
  double _drag = 0;

  void _onDrag(DragUpdateDetails d) {
    _drag += d.delta.dy;
    while (_drag <= -_stepPx) {
      _drag += _stepPx;
      widget.onStep(1);
    }
    while (_drag >= _stepPx) {
      _drag -= _stepPx;
      widget.onStep(-1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = _Pal.of(context);

    Widget chevron(IconData icon, int by, bool enabled) => InkResponse(
      onTap: enabled ? () => widget.onStep(by) : null,
      radius: 22,
      child: SizedBox(
        width: 56,
        height: 36,
        child: Icon(
          icon,
          size: 24,
          color: enabled ? pal.muted : pal.muted.withAlpha(70),
        ),
      ),
    );

    return SizedBox(
      width: 92,
      child: Column(
        children: [
          chevron(Icons.keyboard_arrow_up, 1, widget.canUp),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: _onDrag,
            onVerticalDragEnd: (_) => _drag = 0,
            child: SizedBox(
              height: 74,
              child: Center(
                child: Text(
                  widget.text,
                  style: _serif(
                    context,
                    46,
                    color: pal.text,
                  ).copyWith(height: 1.4),
                ),
              ),
            ),
          ),
          Text(widget.label, style: _sans(context, 12, color: pal.muted)),
          chevron(Icons.keyboard_arrow_down, -1, widget.canDown),
        ],
      ),
    );
  }
}

class _CompleteCard extends StatelessWidget {
  final _Pal pal;
  final int day, minutes, nextNumber;
  final PlanDay? next;
  final VoidCallback onNext;
  const _CompleteCard({
    required this.pal,
    required this.day,
    required this.minutes,
    required this.next,
    required this.nextNumber,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 12),
        Container(
          width: 150,
          height: 150,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: pal.card, shape: BoxShape.circle),
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: pal.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check, size: 40, color: pal.onPrimary),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          context.t.momentMadeUpper,
          style: _sans(
            context,
            10,
            color: pal.primary,
            w: FontWeight.w700,
            ls: 1,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          context.t.dayComplete(day),
          style: _serif(context, 34, color: pal.text),
        ),
        const SizedBox(height: 8),
        Text(
          context.t.phoneFreeToday(minutes),
          textAlign: TextAlign.center,
          style: _sans(context, 12, color: pal.muted),
        ),
        const SizedBox(height: 22),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Icon(Icons.nights_stay_outlined, size: 20, color: pal.primary),
              const SizedBox(height: 8),
              Text(
                next == null
                    ? context.t.planFinished
                    : context.t.nextStepTomorrow,
                textAlign: TextAlign.center,
                style: _serif(context, 20, color: pal.text),
              ),
              const SizedBox(height: 6),
              Text(
                context.t.nothingElseToday,
                textAlign: TextAlign.center,
                style: _sans(context, 11, color: pal.muted),
              ),
            ],
          ),
        ),
        if (next != null) ...[
          const SizedBox(height: 12),
          GestureDetector(
            onTap: onNext,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: pal.card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: pal.hero,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _iconFor(next!.category),
                      size: 20,
                      color: pal.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t.upNextDay(nextNumber),
                          style: _sans(
                            context,
                            9,
                            color: pal.muted,
                            w: FontWeight.w700,
                            ls: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.t.planStepText(next!.step.title),
                          style: _serif(context, 17, color: pal.text),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: pal.muted),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Shown when the last day of the plan has passed.
class _PlanFinishedCard extends StatelessWidget {
  final _Pal pal;
  final PlanData plan;
  final bool showLookBack;
  final VoidCallback onStartNew;

  const _PlanFinishedCard({
    required this.pal,
    required this.plan,
    required this.showLookBack,
    required this.onStartNew,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final totalMinutes = plan.completed.fold<int>(
      0,
      (sum, day) => sum + (plan.minutesDone[day] ?? plan.minutesFor(day)),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Container(
            width: 104,
            height: 104,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: pal.hero, shape: BoxShape.circle),
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: pal.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.emoji_events_outlined,
                size: 32,
                color: pal.onPrimary,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            t.planCompleteTitle.toUpperCase(),
            style: _sans(
              context,
              10,
              color: pal.primary,
              w: FontWeight.w700,
              ls: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t.daysCompleted(plan.completed.length, plan.total),
            textAlign: TextAlign.center,
            style: _serif(context, 28, color: pal.text),
          ),
          const SizedBox(height: 8),
          Text(
            t.totalPhoneFree(totalMinutes),
            textAlign: TextAlign.center,
            style: _sans(context, 12, color: pal.muted, h: 1.5),
          ),
          if (showLookBack) ...[
            const SizedBox(height: 6),
            Text(
              t.planCompleteHint,
              textAlign: TextAlign.center,
              style: _sans(context, 12, color: pal.muted, h: 1.5),
            ),
          ],
          const SizedBox(height: 20),
          _PrimaryButton(
            pal: pal,
            label: t.startNewPlan,
            icon: Icons.refresh_rounded,
            onTap: onStartNew,
          ),
        ],
      ),
    );
  }
}

class _FutureCard extends StatelessWidget {
  final PlanDay day;
  final int minutes, daysAway;
  final _Pal pal;
  const _FutureCard({
    required this.day,
    required this.minutes,
    required this.daysAway,
    required this.pal,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _Shell(
          pal: pal,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Row(
                children: [
                  Text(
                    context.t.dayUpperNumber(day.day),
                    style: _sans(
                      context,
                      10,
                      color: pal.primary,
                      w: FontWeight.w700,
                      ls: 1,
                    ),
                  ),
                  const Spacer(),
                  _Tag(
                    pal: pal,
                    icon: Icons.lock_outline,
                    text: context.t.availableInDays(daysAway),
                  ),
                ],
              ),
            ),
            _Hero(category: day.category, pal: pal, faded: true),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t.planStepText(day.step.title),
                    style: _serif(context, 24, color: pal.text),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.t.planStepText(day.step.description),
                    style: _sans(context, 12, color: pal.muted, h: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(Icons.schedule, size: 18, color: pal.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.t.futureStepInfo,
                  style: _sans(context, 11, color: pal.muted, h: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PastCard extends StatelessWidget {
  final PlanDay day;
  final int minutes;
  final _Pal pal;
  final bool done;
  const _PastCard({
    required this.day,
    required this.minutes,
    required this.pal,
    required this.done,
  });

  @override
  Widget build(BuildContext context) {
    return _Shell(
      pal: pal,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Row(
            children: [
              Text(
                context.t.dayUpperNumber(day.day),
                style: _sans(
                  context,
                  10,
                  color: pal.primary,
                  w: FontWeight.w700,
                  ls: 1,
                ),
              ),
              const Spacer(),
              _Tag(
                pal: pal,
                icon: done ? Icons.check : null,
                text: done
                    ? context.t.completedGentlyUpper
                    : context.t.notCompletedUpper,
              ),
            ],
          ),
        ),
        _Hero(category: day.category, pal: pal, faded: !done),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _momentTitle(context, day, minutes),
                style: _serif(context, 24, color: pal.text),
              ),
              const SizedBox(height: 6),
              Text(
                done
                    ? context.t.planStepText(day.step.description)
                    : context.t.freshStart,
                style: _sans(context, 12, color: pal.muted, h: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MomentScreen extends StatefulWidget {
  final int dayNumber, minutes;
  final String title, description, timeOfDay;
  final MomentSession? resume;
  const _MomentScreen({
    required this.dayNumber,
    required this.minutes,
    required this.title,
    required this.description,
    required this.timeOfDay,
    this.resume,
  });

  @override
  State<_MomentScreen> createState() => _MomentScreenState();
}

class _MomentScreenState extends State<_MomentScreen> {
  MomentSession? _session;
  Timer? _timer;
  bool _finished = false;
  bool _busy = false; // voorkomt dubbel tikken op Pauze/Hervat
  bool _checking = false; // voorkomt dubbele eindcontrole
  DateTime? get _pausedAt => _momentPausedAt;

  bool get _paused => _pausedAt != null;
  DateTime get _clock => _now();

  Duration get _total => Duration(minutes: widget.minutes);
  Duration get _left {
    final s = _session;
    if (s == null) return _total;
    final d = s.end.difference(_clock);
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _session = widget.resume;
    if (_session != null) _startTicker();
    // Luisteren naar wijzigingen vanaf andere schermen (pauze, hervatten,
    // starten, afronden) en meteen de laatst opgeslagen stand ophalen.
    _planTick.addListener(_syncFromStore);
    _syncFromStore();
  }

  /// Leest het moment opnieuw uit de opslag, zodat dit scherm precies
  /// dezelfde start- en pauzetijd gebruikt als alle andere schermen.
  Future<void> _syncFromStore() async {
    final s = await _activeMoment();
    if (!mounted || _finished) return;

    if (s == null || s.day != widget.dayNumber) {
      if (_session != null) {
        // Elders afgerond of geannuleerd: dit scherm hoeft niets meer te doen.
        _timer?.cancel();
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          _finished = true;
          Navigator.of(context).pop(); // zonder resultaat
        } else {
          setState(() => _session = null);
        }
      }
      return;
    }

    final wasIdle = _session == null;
    setState(() => _session = s);
    if (wasIdle) _startTicker();
  }

  /// Bij hervatten schuiven we de starttijd op met de pauzeduur.
  Future<void> _shiftStart(Duration by) async {
    final s = _session;
    if (s == null) return;

    final moved = s.start.add(by);
    await MomentRepository.updateMomentStart(moved);
    _session = MomentSession(s.day, s.minutes, moved);
  }

  Future<void> _togglePause() async {
    if (_session == null || _busy) return;
    _busy = true;
    try {
      if (_paused) {
        final by = DateTime.now().difference(_pausedAt!);
        await _shiftStart(by);
        await _setPaused(null);
      } else {
        await _setPaused(DateTime.now());
      }
    } finally {
      _busy = false;
    }
    if (!mounted) return;
    setState(() {});
    // Alle andere schermen herladen start- en pauzetijd
    _planChanged();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!_paused && _left == Duration.zero) {
        _finishIfReallyDone();
      } else {
        // Ook tijdens pauze opnieuw tekenen, zodat knop en tekst meelopen
        // als er op een ander scherm gepauzeerd of hervat is.
        setState(() {});
      }
    });
  }

  /// Eerst opnieuw lezen: misschien is de starttijd elders verschoven.
  Future<void> _finishIfReallyDone() async {
    if (_checking) return;
    _checking = true;
    try {
      await _syncFromStore();
    } finally {
      _checking = false;
    }
    if (!mounted || _finished) return;
    if (_session != null && !_paused && _left == Duration.zero) {
      _complete(widget.minutes);
    }
  }

  Future<void> _begin() async {
    await PlanService.startMoment(widget.dayNumber, widget.minutes);
    final s = await _activeMoment();
    if (!mounted) return;
    setState(() => _session = s);
    _startTicker();
    // Andere schermen laten weten dat het moment loopt
    _planChanged();
  }

  void _complete(int minutes) {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    Navigator.of(context).pop(minutes);
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this moment?'),
        content: const Text(
          'The minutes you have done so far will still be counted. You can continue later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel moment'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || _finished) return;
    final st = _session;
    final doneMin = st == null
        ? 0
        : (_clock.difference(st.start).inSeconds ~/ 60)
              .clamp(0, widget.minutes)
              .toInt();
    if (doneMin > 0) {
      _complete(doneMin);
      return;
    }
    _finished = true;
    _timer?.cancel();
    await _clearMoment();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _planTick.removeListener(_syncFromStore);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = _Pal.of(context);
    final running = _session != null;
    final progress = running
        ? 1 - _left.inMilliseconds / _total.inMilliseconds
        : 0.0;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(1.15)),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Row(
                      children: [
                        Icon(Icons.chevron_left, color: pal.muted),
                        Text(
                          context.t.back,
                          style: _sans(context, 12, color: pal.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        context.t.todayActivityUpper(widget.dayNumber),
                        style: _sans(
                          context,
                          10,
                          color: pal.primary,
                          w: FontWeight.w700,
                          ls: 1,
                        ),
                      ),
                      const Spacer(),
                      _Tag(
                        pal: pal,
                        icon: Icons.wb_twilight,
                        text: context.t
                            .localizedTimeOfDay(widget.timeOfDay)
                            .toUpperCase(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
                    decoration: BoxDecoration(
                      color: pal.card,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          width: 230,
                          height: 230,
                          child: CustomPaint(
                            painter: _RingPainter(
                              progress: progress.clamp(0.0, 1.0),
                              color: pal.primary,
                              track: pal.line,
                            ),
                            child: Center(
                              child: Text(
                                _mmss(_left),
                                style: _serif(context, 44, color: pal.text),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: _serif(context, 26, color: pal.text),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.description,
                          textAlign: TextAlign.center,
                          style: _sans(context, 12, color: pal.muted, h: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: pal.card,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 18,
                          color: pal.muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            running
                                ? (_paused
                                      ? 'Paused. Your time is waiting. Press Resume when you are ready.'
                                      : context.t.phoneInBoxRunning(_boxName))
                                : context.t.phoneInBoxBeforeStart(_boxName),
                            style: _sans(context, 11, color: pal.muted, h: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (!running) ...[
                    _PrimaryButton(
                      pal: pal,
                      label: context.t.startTheMoment,
                      icon: Icons.play_arrow_rounded,
                      onTap: _begin,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.t.boxAutomaticStart(_boxName),
                      textAlign: TextAlign.center,
                      style: _sans(context, 10, color: pal.muted, h: 1.4),
                    ),
                  ] else ...[
                    OutlinedButton.icon(
                      onPressed: _togglePause,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: pal.primary,
                        minimumSize: const Size.fromHeight(56),
                        side: BorderSide(color: pal.primary),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: Icon(
                        _paused ? Icons.play_arrow_rounded : Icons.pause,
                        size: 20,
                      ),
                      label: Text(_paused ? 'Resume' : 'Pause'),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton(
                        style: TextButton.styleFrom(foregroundColor: pal.muted),
                        onPressed: _cancel,
                        child: Text(context.t.cancel),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color, track;
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 8;
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = track;
    canvas.drawCircle(center, radius, trackPaint);
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.progress != progress;
}

// ───────────────────────── Today-pagina ─────────────────────────
class TodayActivity extends StatefulWidget {
  const TodayActivity({super.key});

  @override
  State<TodayActivity> createState() => _TodayActivityState();
}

class _TodayActivityState extends State<TodayActivity> {
  PlanData? _plan;
  MomentSession? _active;
  Timer? _ticker;
  int _partial = 0;

  @override
  void initState() {
    super.initState();
    _planTick.addListener(_onTick);
    _load();
  }

  void _onTick() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    _planTick.removeListener(_onTick);
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    var plan = await PlanService.load();
    var active = await _activeMoment();
    if (active != null && !_now().isBefore(active.end)) {
      if (!plan.completed.contains(active.day)) {
        await _applySession(
          plan.days[active.day - 1],
          active.minutes,
          plan.minutesFor(active.day),
        );
      }
      await _clearMoment();
      active = null;
      plan = await PlanService.load();
    }
    final partial = await _partialMin(plan.currentDay);
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _active = active;
      _partial = partial;
    });
    _ticker?.cancel();
    _ticker = null;
    if (active != null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        final a = _active;
        if (a != null && !_now().isBefore(a.end)) {
          _load();
        } else {
          setState(() {});
        }
      });
    }
  }

  Future<void> _openMoment(PlanData plan, PlanDay day) async {
    final running = _active != null && _active!.day == day.day ? _active : null;
    // Only one timer at a time: a running mode timer blocks a new daily step.
    if (running == null && FocusTimerService.instance.timerStarted) {
      await showBusyNotice(context, message: context.t.timerBusyByMode);
      return;
    }
    final goal = plan.minutesFor(day.day);
    final before = await _partialMin(day.day);
    final minutes = running?.minutes ?? (goal - before).clamp(1, goal).toInt();
    if (!mounted) return;
    final result = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => _MomentScreen(
          dayNumber: day.day,
          minutes: minutes,
          title: _momentTitle(context, day, goal),
          description: context.t.planStepText(day.step.description),
          timeOfDay: plan.timeOfDay,
          resume: running,
        ),
      ),
    );
    await _applyMomentResult(day, result, goal);
    await _load();
    _planChanged();
  }

  Future<void> _changeTime(
    PlanData plan,
    int day,
    int minutes,
    _Pal pal,
  ) async {
    final m = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (ctx) => _GoalSheet(pal: pal, minutes: minutes),
    );
    if (m != null) {
      await PlanService.setGoal(day, m);
      await _load();
      _planChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    if (plan == null) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final pal = _Pal.of(context);

    // After the last day there is no challenge left: show the finish card.
    if (plan.isOver) {
      return _PlanFinishedCard(
        pal: pal,
        plan: plan,
        showLookBack: false,
        onStartNew: () async {
          if (!await _confirmAndRestartPlan(context)) return;
          if (!mounted) return;
          await _load();
          _planChanged();
        },
      );
    }

    final d = plan.currentDay.clamp(1, plan.total);
    final day = plan.days[d - 1];
    final done = plan.completed.contains(d);
    // De titel blijft het doel van vandaag (bv. 45 min), ook na eerder stoppen
    final minutes = plan.minutesFor(d);
    final running = _active != null && _active!.day == d ? _active : null;
    final tip = context.t.dailyTips[d % context.t.dailyTips.length];

    final totalSec = minutes * 60;
    int elapsedSec = 0;
    if (done) {
      elapsedSec = ((plan.minutesDone[d] ?? minutes) * 60)
          .clamp(0, totalSec)
          .toInt();
    } else if (running != null) {
      final left = running.end.difference(_now()).inSeconds;
      final session = (running.minutes * 60 - left)
          .clamp(0, running.minutes * 60)
          .toInt();
      elapsedSec = (_partial * 60 + session).clamp(0, totalSec).toInt();
    } else {
      elapsedSec = (_partial * 60).clamp(0, totalSec).toInt();
    }
    final fraction = totalSec == 0 ? 0.0 : elapsedSec / totalSec;
    final doneMin = elapsedSec ~/ 60;
    final leftMin = ((totalSec - elapsedSec) / 60).ceil();
    final freeText = done
        ? (doneMin < minutes
              ? 'You gave $doneMin of $minutes minutes. Every moment counts.'
              : 'You made time for yourself. Every moment counts.')
        : (running != null || _partial > 0
              ? "You're doing beautifully. Just $leftMin ${leftMin == 1 ? 'minute' : 'minutes'} to go."
              : 'A little time away makes room for more.');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Dagbalk
        Row(
          children: [
            Text(
              context.t.dayOfPlan(d, plan.total),
              style: _sans(context, 13, color: pal.text, w: FontWeight.w600),
            ),
            const Spacer(),
            Text(
              context.t.yourDayPlanUpper(plan.total),
              style: _sans(
                context,
                9,
                color: pal.muted,
                w: FontWeight.w600,
                ls: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 1; i <= plan.total; i++) ...[
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: plan.completed.contains(i)
                        ? pal.primary
                        : (i == d ? pal.primary.withAlpha(110) : pal.line),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (i != plan.total) const SizedBox(width: 3),
            ],
          ],
        ),
        const SizedBox(height: 20),

        // Activiteitskaart
        _Shell(
          pal: pal,
          children: [
            Stack(
              children: [
                done
                    ? Container(
                        height: 150,
                        width: double.infinity,
                        color: pal.hero,
                        alignment: Alignment.center,
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            color: pal.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check,
                            size: 34,
                            color: pal.onPrimary,
                          ),
                        ),
                      )
                    : _Hero(category: day.category, pal: pal),
                if (done)
                  Positioned(
                    top: 14,
                    right: 14,
                    child: _Tag(text: context.t.completedUpper, pal: pal),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        context.t.todaysChallengeUpper,
                        style: _sans(
                          context,
                          10,
                          color: pal.primary,
                          w: FontWeight.w700,
                          ls: 1,
                        ),
                      ),
                      const Spacer(),
                      Icon(Icons.timer_outlined, size: 14, color: pal.muted),
                      const SizedBox(width: 4),
                      Text(
                        context.t.shortDuration(minutes),
                        style: _sans(context, 11, color: pal.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _momentTitle(context, day, minutes),
                    style: _serif(context, 26, color: pal.text),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    done
                        ? context.t.wellDoneMadeTime
                        : context.t.planStepText(day.step.description),
                    style: _sans(context, 12, color: pal.muted, h: 1.5),
                  ),
                  if (!done) ...[
                    const SizedBox(height: 18),
                    if (running != null) ...[
                      Row(
                        children: [
                          Icon(
                            _momentPausedAt != null
                                ? Icons.pause_circle_outline
                                : Icons.hourglass_bottom,
                            size: 16,
                            color: pal.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            context.t.inProgressLeft(
                              _mmss(running.end.difference(_now())),
                            ),
                            style: _sans(
                              context,
                              12,
                              color: pal.primary,
                              w: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _PrimaryButton(
                        pal: pal,
                        label: context.t.openMoment,
                        icon: Icons.timer_outlined,
                        onTap: () => _openMoment(plan, day),
                      ),
                    ] else ...[
                      _PrimaryButton(
                        pal: pal,
                        label: _partial > 0
                            ? "Continue today's session"
                            : context.t.startActivity,
                        icon: Icons.play_arrow_rounded,
                        onTap: () => _openMoment(plan, day),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: pal.muted,
                          ),
                          onPressed: () => _changeTime(plan, d, minutes, pal),
                          icon: const Icon(Icons.alarm, size: 16),
                          label: Text(
                            context.t.changeTime,
                            style: _sans(context, 12, color: pal.muted),
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: appCardDecoration(context, radius: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Phone-free today',
                    style: _sans(
                      context,
                      13,
                      color: pal.text,
                      w: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$doneMin/$minutes min',
                    style: _sans(
                      context,
                      12,
                      color: pal.text,
                      w: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: 8,
                  backgroundColor: pal.line,
                  valueColor: AlwaysStoppedAnimation<Color>(pal.primary),
                ),
              ),
              const SizedBox(height: 10),
              Text(freeText, style: _sans(context, 11, color: pal.muted)),
            ],
          ),
        ),

        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.wb_sunny_outlined, size: 16, color: pal.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tip,
                style: _sans(context, 12, color: pal.muted, h: 1.5),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
