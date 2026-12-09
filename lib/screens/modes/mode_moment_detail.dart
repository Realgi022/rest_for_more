import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rest_for_more/localization/app_language.dart';
import 'package:rest_for_more/models/mode_schedule.dart';
import 'package:rest_for_more/models/mode_task.dart';
import 'package:rest_for_more/models/mode_task_presets.dart';
import 'package:rest_for_more/services/mode_schedule_service.dart';
import 'package:rest_for_more/services/focus_history_service.dart';
import 'package:rest_for_more/services/timer_service.dart';
import 'package:rest_for_more/controllers/time_format_controller.dart';
import 'package:rest_for_more/controllers/week_start_controller.dart';
import 'package:rest_for_more/widgets/busy_notice.dart';
import 'package:rest_for_more/widgets/cooldown_dialog.dart';
import 'package:rest_for_more/services/plan_service.dart';

// Lettertypen komen uit het app-thema, zodat deze pagina er hetzelfde uitziet
// als de andere pagina's.
TextStyle _serif(BuildContext c, double? size, {Color? color}) {
  final base = Theme.of(c).textTheme.headlineMedium ?? const TextStyle();
  return base.copyWith(fontSize: size, color: color);
}

TextStyle _sans(
  BuildContext c,
  double? size, {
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

/// Zelfde kleuren als de Today- en Progress-pagina.
class ModePalette {
  final Color card, hero, primary, onPrimary, text, muted, line;
  const ModePalette(
    this.card,
    this.hero,
    this.primary,
    this.onPrimary,
    this.text,
    this.muted,
    this.line,
  );

  static ModePalette of(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.brightness == Brightness.dark) {
      final bg = theme.scaffoldBackgroundColor;
      Color lift(double a) =>
          Color.alphaBlend(Colors.white.withValues(alpha: a), bg);
      return ModePalette(
        lift(0.10),
        lift(0.17),
        const Color(0xFFD8B79B),
        const Color(0xFF2A1F19),
        const Color(0xFFF3EDE4),
        const Color(0xFFEBE6DA),
        lift(0.26),
      );
    }
    return const ModePalette(
      Color(0xFFEBE6DA),
      Color(0xFFF4F0E7),
      Color(0xFF7B563D),
      Colors.white,
      Color(0xFF4E3B31),
      Color(0xFF796759),
      Color(0xFFD9D0BF),
    );
  }
}

/// Today en Progress tonen hun tekst iets groter; hier ook, zodat het gelijk is.
Widget _scaled(BuildContext context, Widget child) => MediaQuery(
  data: MediaQuery.of(context)
      .copyWith(textScaler: const TextScaler.linear(1.15)),
  child: child,
);

class _PillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool filled;
  const _PillButton({
    required this.label,
    required this.onTap,
    this.filled = true,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    final textStyle = _sans(
      context,
      14,
      color: filled ? pal.onPrimary : pal.text,
      w: FontWeight.w600,
    );
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: filled
          ? FilledButton(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                backgroundColor: pal.primary,
                foregroundColor: pal.onPrimary,
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
              ),
              child: Text(label, style: textStyle),
            )
          : OutlinedButton(
              onPressed: onTap,
              style: OutlinedButton.styleFrom(
                foregroundColor: pal.text,
                minimumSize: const Size.fromHeight(52),
                side: BorderSide(color: pal.line),
                shape: const StadiumBorder(),
              ),
              child: Text(label, style: textStyle),
            ),
    );
  }
}

class ModeMomentScreen extends StatefulWidget {
  final ModeId modeId;

  const ModeMomentScreen({super.key, this.modeId = ModeId.focus});

  @override
  State<ModeMomentScreen> createState() => _ModeMomentScreenState();
}

/// Korte naam die ook werkt voor oudere verwijzingen naar het Focus-scherm.
class FocusMomentScreen extends ModeMomentScreen {
  const FocusMomentScreen({super.key});
}

class _ModeMomentScreenState extends State<ModeMomentScreen> {
  final timer = FocusTimerService.instance;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([timer, timeFormatController]),
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(toolbarHeight: 44),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: _scaled(
                context,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Header(modeId: widget.modeId),
                    const SizedBox(height: 18),
                    _TimerCard(modeId: widget.modeId),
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

class _Header extends StatelessWidget {
  final ModeId modeId;

  const _Header({required this.modeId});

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.6);
    // Zelfde opbouw als de Today-pagina: titel zonder schaling, ondertitel
    // in bodyMedium met gedempte kleur.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: Text(
            context.t.modeName(modeId.value),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          context.t.modeMomentTimer(modeId.value),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: muted),
        ),
      ],
    );
  }
}

class _TimerCard extends StatelessWidget {
  final ModeId modeId;

  const _TimerCard({required this.modeId});

  @override
  Widget build(BuildContext context) {
    final timer = FocusTimerService.instance;

    if (timer.timerStarted) {
      final running = timer.activeModeId;

      if (running == null || running == modeId) return const _ActiveTimerCard();

      // Another mode owns the timer: say so, and still allow planning this one.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _OtherModeRunningCard(runningMode: running),
          const SizedBox(height: 36),
          _ModeScheduleSection(modeId: modeId),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InactiveTimerCard(modeId: modeId),
        const SizedBox(height: 36),
        _ModeScheduleSection(modeId: modeId),
        if (modeId == ModeId.focus) ...[
          const SizedBox(height: 36),
          const _FocusHistorySection(),
        ],
      ],
    );
  }
}

class _OtherModeRunningCard extends StatelessWidget {
  final ModeId runningMode;

  const _OtherModeRunningCard({required this.runningMode});

  @override
  Widget build(BuildContext context) {
    final timer = FocusTimerService.instance;
    final pal = ModePalette.of(context);
    final t = context.t;
    final name = t.modeName(runningMode.value);

    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        return Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
              decoration: BoxDecoration(
                color: pal.hero,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Icon(Icons.timer_outlined, size: 26, color: pal.primary),
                  const SizedBox(height: 10),
                  Text(
                    t.modeIsRunning(name),
                    textAlign: TextAlign.center,
                    style: _serif(context, 24, color: pal.text),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    timer.isPaused ? t.pause : _clockText(timer.remaining),
                    style: _serif(context, 40, color: pal.primary),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t.oneModeAtATime,
                    textAlign: TextAlign.center,
                    style: _sans(context, 13, color: pal.muted, h: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _PillButton(
              label: t.goToMode(name),
              onTap: () => context.go('/modes/${runningMode.value}'),
            ),
          ],
        );
      },
    );
  }
}

class _InactiveTimerCard extends StatefulWidget {
  final ModeId modeId;
  const _InactiveTimerCard({required this.modeId});

  @override
  State<_InactiveTimerCard> createState() => _InactiveTimerCardState();
}

class _InactiveTimerCardState extends State<_InactiveTimerCard> {
  static const _hintPrefsKey = 'timer_scroll_hint_seen';

  final timer = FocusTimerService.instance;

  // Hidden until the saved value is read, so it does not flash for people
  // who already know that the numbers can be scrolled.
  bool _hintSeen = true;

  @override
  void initState() {
    super.initState();
    _loadHint();
  }

  Future<void> _loadHint() async {
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool(_hintPrefsKey) ?? false;
    if (!mounted) return;
    setState(() => _hintSeen = seen);
  }

  Future<void> _markHintSeen() async {
    if (_hintSeen) return;
    setState(() => _hintSeen = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hintPrefsKey, true);
  }

  int get _h => timer.selectedHours;
  int get _m => timer.selectedMinutes;
  int get _s => timer.selectedSeconds;

  int get _total => _h * 3600 + _m * 60 + _s;

  void _set(int h, int m, int s) {
    timer.setDuration(hours: h, minutes: m, seconds: s);
  }

  Future<void> _start() async {
    if (_total == 0) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(content: Text('Choose a time first.')),
      );
      return;
    }

    // Only one timer at a time: a running daily step blocks a mode timer.
    var momentRunning = false;
    try {
      momentRunning = await PlanService.activeMoment() != null;
    } catch (_) {}
    if (!mounted) return;
    if (momentRunning) {
      await showBusyNotice(context, message: context.t.timerBusyByMoment);
      return;
    }

    _rememberUsedDuration(_total);
    timer.startTimer(modeId: widget.modeId);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) => _buildCard(context),
    );
  }

  Widget _buildCard(BuildContext context) {
    final pal = ModePalette.of(context);
    final t = context.t;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 18),
          decoration: BoxDecoration(
            color: pal.hero,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TimeStepper(
                    value: _h,
                    max: 23,
                    label: t.hours.toLowerCase(),
                    onChanged: (v) => _set(v, _m, _s),
                    onScrolled: _markHintSeen,
                  ),
                  const _Colon(),
                  _TimeStepper(
                    value: _m,
                    max: 59,
                    label: t.minutesLabel.toLowerCase(),
                    onChanged: (v) => _set(_h, v, _s),
                    onScrolled: _markHintSeen,
                  ),
                  const _Colon(),
                  _TimeStepper(
                    value: _s,
                    max: 59,
                    label: t.seconds.toLowerCase(),
                    onChanged: (v) => _set(_h, _m, v),
                    onScrolled: _markHintSeen,
                  ),
                ],
              ),
              if (!_hintSeen) ...[
                const SizedBox(height: 10),
                _ScrollHint(text: t.swipeToSetTime),
              ],
              const SizedBox(height: 14),
              _TimerPresets(
                currentSeconds: _total,
                onApply: (seconds) =>
                    _set(seconds ~/ 3600, (seconds % 3600) ~/ 60, seconds % 60),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _PillButton(label: t.start, onTap: _start),
        const SizedBox(height: 12),
        _PillButton(
          label: t.planMode(t.modeName(widget.modeId.value)),
          filled: false,
          onTap: () => openScheduleForm(context, widget.modeId),
        ),
      ],
    );
  }
}

class _ScrollHint extends StatelessWidget {
  final String text;

  const _ScrollHint({required this.text});

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.swap_vert_rounded, size: 18, color: pal.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: _sans(context, 12, color: pal.muted),
          ),
        ),
      ],
    );
  }
}

class _Colon extends StatelessWidget {
  const _Colon();

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 52),
      child: Text(':', style: _serif(context, 34, color: pal.muted)),
    );
  }
}

/// Getal met pijltjes erboven en eronder. Tikken op een pijltje of
/// omhoog/omlaag scrollen op het getal verandert de waarde.
class _TimeStepper extends StatefulWidget {
  final int value;
  final int max;
  final String label;
  final ValueChanged<int> onChanged;
  final String Function(int)? format;

  /// Called when the number was changed by dragging on it.
  final VoidCallback? onScrolled;

  const _TimeStepper({
    required this.value,
    required this.max,
    required this.label,
    required this.onChanged,
    this.format,
    this.onScrolled,
  });

  @override
  State<_TimeStepper> createState() => _TimeStepperState();
}

class _TimeStepperState extends State<_TimeStepper> {
  late final FixedExtentScrollController _controller;
  int? _lastPickerValue;

  @override
  void initState() {
    super.initState();
    _controller = FixedExtentScrollController(initialItem: widget.value);
  }

  @override
  void didUpdateWidget(covariant _TimeStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        _lastPickerValue != widget.value &&
        _controller.hasClients &&
        _wrap(_controller.selectedItem) != widget.value) {
      final cycle = widget.max + 1;
      final currentItem = _controller.selectedItem;
      final cycleStart = currentItem - currentItem % cycle;
      var targetItem = cycleStart + widget.value;
      if (targetItem - currentItem > cycle ~/ 2) targetItem -= cycle;
      if (targetItem - currentItem < -(cycle ~/ 2)) targetItem += cycle;
      _controller.animateToItem(
        targetItem,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int _wrap(int value) {
    final n = widget.max + 1;
    return ((value % n) + n) % n;
  }

  void _step(int by) => widget.onChanged(_wrap(widget.value + by));

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);

    Widget chevron(IconData icon, int by) => InkResponse(
      onTap: () => _step(by),
      radius: 22,
      child: SizedBox(
        width: 56,
        height: 36,
        child: Icon(icon, size: 24, color: pal.muted),
      ),
    );

    return SizedBox(
      width: 92,
      child: Column(
        children: [
          Text(widget.label, style: _sans(context, 12, color: pal.muted)),
          const SizedBox(height: 4),
          chevron(Icons.keyboard_arrow_up, -1),
          SizedBox(
            height: 156,
            child: Stack(
              children: [
                NotificationListener<ScrollStartNotification>(
                  onNotification: (notification) {
                    if (notification.dragDetails != null) {
                      widget.onScrolled?.call();
                    }
                    return false;
                  },
                  child: CupertinoPicker(
                    scrollController: _controller,
                    itemExtent: 52,
                    looping: true,
                    diameterRatio: 100,
                    squeeze: 1,
                    backgroundColor: Colors.transparent,
                    selectionOverlay: const SizedBox.shrink(),
                    children: List.generate(
                      widget.max + 1,
                      (index) => Center(
                        child: Text(
                          widget.format?.call(index) ??
                              index.toString().padLeft(2, '0'),
                          style: _serif(
                            context,
                            32,
                            color: pal.text,
                          ).copyWith(height: 1),
                        ),
                      ),
                    ),
                    onSelectedItemChanged: (index) {
                      _lastPickerValue = _wrap(index);
                      widget.onChanged(_lastPickerValue!);
                    },
                  ),
                ),
                Positioned(
                  left: 4,
                  right: 4,
                  top: 52,
                  height: 52,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: pal.card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.center,
                    child: Text(
                      widget.format?.call(widget.value) ??
                          widget.value.toString().padLeft(2, '0'),
                      textAlign: TextAlign.center,
                      style: _serif(
                        context,
                        32,
                        color: pal.text,
                      ).copyWith(height: 1),
                    ),
                  ),
                ),
              ],
            ),
          ),
          chevron(Icons.keyboard_arrow_down, 1),
        ],
      ),
    );
  }
}

class _TimerPresets extends StatefulWidget {
  final int currentSeconds;
  final ValueChanged<int> onApply;

  const _TimerPresets({required this.currentSeconds, required this.onApply});

  @override
  State<_TimerPresets> createState() => _TimerPresetsState();
}

const _presetsPrefsKey = 'timer_custom_presets';
const _builtInPresets = [600, 1200, 1800]; // fixed: 10, 20 and 30 minutes
const _maxCustomPresets = 3; // 3 fixed + 3 used = 6 presets at most

/// Remembers a time that was started, so it shows up next to the fixed 10, 20
/// and 30 minute presets. Only the 3 most recent are kept: a new time pushes
/// out the oldest one.
Future<void> _rememberUsedDuration(int seconds) async {
  if (seconds <= 0 || _builtInPresets.contains(seconds)) return;

  final prefs = await SharedPreferences.getInstance();
  final saved = (prefs.getStringList(_presetsPrefsKey) ?? const <String>[])
      .map(int.tryParse)
      .whereType<int>()
      .where((s) => s > 0 && s != seconds)
      .toList();

  saved.insert(0, seconds);

  await prefs.setStringList(
    _presetsPrefsKey,
    saved.take(_maxCustomPresets).map((s) => s.toString()).toList(),
  );
}

class _TimerPresetsState extends State<_TimerPresets> {
  List<int> _custom = []; // most recently used first

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = (prefs.getStringList(_presetsPrefsKey) ?? const <String>[])
        .map(int.tryParse)
        .whereType<int>()
        .where((s) => s > 0 && !_builtInPresets.contains(s))
        .take(_maxCustomPresets)
        .toList();
    if (!mounted) return;
    setState(() => _custom = saved);
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _presetsPrefsKey,
      _custom.map((s) => s.toString()).toList(),
    );
  }

  Future<void> _removeCustom(int seconds) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${_presetLabel(seconds)}?'),
        content: const Text('This preset will be removed from your list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove != true) return;

    setState(() => _custom = _custom.where((s) => s != seconds).toList());
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.currentSeconds;

    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final seconds in _builtInPresets)
              _PresetChip(
                label: _presetLabel(seconds),
                selected: current == seconds,
                onTap: () => widget.onApply(seconds),
              ),
            for (final seconds in ([..._custom]..sort()))
              _PresetChip(
                label: _presetLabel(seconds),
                selected: current == seconds,
                onTap: () => widget.onApply(seconds),
                onLongPress: () => _removeCustom(seconds),
              ),
          ],
        ),
      ],
    );
  }
}

String _presetLabel(int totalSeconds) {
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;

  final parts = <String>[];
  if (hours > 0) parts.add('$hours h');
  if (minutes > 0) parts.add('$minutes min');
  if (seconds > 0) parts.add('$seconds sec');
  return parts.join(' ');
}

class _PresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;

  const _PresetChip({
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    final textColor = selected ? pal.onPrimary : pal.text;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: selected
              ? pal.primary
              : Theme.of(context).scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: selected ? pal.primary : pal.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: _sans(context, 12, color: textColor, w: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> openScheduleForm(
  BuildContext context,
  ModeId modeId, {
  ModeSchedule? existingSchedule,
  bool tasksOnly = false,
}) async {
  final pal = ModePalette.of(context);
  final result = await showModalBottomSheet<_ScheduleFormResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _scaled(
      context,
      _ScheduleFormSheet(
        modeId: modeId,
        schedule: existingSchedule,
        pal: pal,
        tasksOnly: tasksOnly,
      ),
    ),
  );

  if (result == null) return;

  if (existingSchedule != null) {
    await modeScheduleService.updateSchedule(
      existingSchedule.copyWith(
        name: result.name,
        dates: result.dates,
        repeatWeekly: result.repeatWeekly,
        weekdays: result.weekdays,
        startTimeMinutes: result.startTimeMinutes,
        endTimeMinutes: result.endTimeMinutes,
        tasks: result.tasks,
      ),
    );
    return;
  }

  final added = await modeScheduleService.addSchedule(
    modeId: modeId,
    name: result.name,
    dates: result.dates,
    repeatWeekly: result.repeatWeekly,
    weekdays: result.weekdays,
    startTimeMinutes: result.startTimeMinutes,
    endTimeMinutes: result.endTimeMinutes,
    tasks: result.tasks,
  );
  if (!added && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.t.scheduleLimitMessage)));
  }
}

class _ModeScheduleSection extends StatefulWidget {
  final ModeId modeId;

  const _ModeScheduleSection({required this.modeId});

  @override
  State<_ModeScheduleSection> createState() => _ModeScheduleSectionState();
}

class _ModeScheduleSectionState extends State<_ModeScheduleSection> {
  bool _isEditing = false;

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([
        modeScheduleService,
        timeFormatController,
        FocusTimerService.instance,
      ]),
      builder: (context, _) {
        final schedules = modeScheduleService.schedulesFor(widget.modeId);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t.plannedMode(
                      context.t.modeName(widget.modeId.value),
                    ),
                    style: _serif(context, 24, color: pal.text),
                  ),
                ),
                IconButton(
                  tooltip: _isEditing ? 'Done' : 'Edit planned schedules',
                  onPressed: () {
                    setState(() {
                      _isEditing = !_isEditing;
                    });
                  },
                  icon: Icon(
                    _isEditing ? Icons.check : Icons.edit_outlined,
                    color: pal.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              context.t.chooseDaysAndTimeWindow,
              style: _sans(context, 13, color: pal.muted),
            ),
            const SizedBox(height: 2),
            Text(
              context.t.schedulesCount(
                schedules.length,
                ModeScheduleService.maxSchedulesPerMode,
              ),
              style: _sans(context, 11, color: pal.muted),
            ),
            const SizedBox(height: 14),
            if (schedules.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: pal.card,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  context.t.noSchedulesYet,
                  style: _sans(context, 13, color: pal.muted),
                ),
              )
            else
              for (final schedule in schedules)
                Builder(
                  builder: (context) {
                    final occurrenceKey = modeScheduleService
                        .activeOccurrenceKey(schedule, DateTime.now());

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        children: [
                          _ScheduleTile(
                            schedule: schedule,
                            isEditing: _isEditing,
                            onTap: () => openScheduleForm(
                              context,
                              widget.modeId,
                              existingSchedule: schedule,
                            ),
                          ),
                          if (occurrenceKey != null)
                            ModeScheduleChecklist(
                              schedule: schedule,
                              occurrenceKey: occurrenceKey,
                            ),
                        ],
                      ),
                    );
                  },
                ),
            if (modeScheduleService.occurrences.any(
              (occurrence) => occurrence.modeId == widget.modeId,
            )) ...[
              const SizedBox(height: 22),
              _ScheduleHistory(modeId: widget.modeId),
            ],
          ],
        );
      },
    );
  }
}

class _ScheduleHistory extends StatelessWidget {
  final ModeId modeId;

  const _ScheduleHistory({required this.modeId});

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    final occurrences = modeScheduleService.occurrences
        .where((occurrence) => occurrence.modeId == modeId)
        .take(5)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.t.scheduleHistory,
          style: _serif(context, 24, color: pal.text),
        ),
        const SizedBox(height: 10),
        for (final occurrence in occurrences)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: pal.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  occurrence.scheduleName,
                  style: _serif(context, 18, color: pal.text),
                ),
                Text(
                  context.t.occurrenceDate(
                    _occurrenceDate(occurrence.startedAt),
                  ),
                  style: _sans(
                    context,
                    13,
                    color: pal.muted,
                    w: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                for (final task in occurrence.tasks)
                  Row(
                    children: [
                      Icon(
                        occurrence.completedTaskIds.contains(task.id)
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        size: 18,
                        color: pal.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          task.title,
                          style: _sans(context, 13, color: pal.text),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

String _occurrenceDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/'
    '${date.year} ${formatEndTime(date)}';

class _ScheduleTile extends StatelessWidget {
  final ModeSchedule schedule;
  final VoidCallback onTap;
  final bool isEditing;

  const _ScheduleTile({
    required this.schedule,
    required this.onTap,
    required this.isEditing,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    final use24 = timeFormatController.value;
    final when = schedule.repeatWeekly
        ? _formatWeekdays(schedule.weekdays, context.t)
        : _datesText(context.t, schedule.dates);

    return Material(
      color: pal.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (schedule.name.isNotEmpty) ...[
                      Text(
                        schedule.name,
                        style: _serif(context, 22, color: pal.text),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      when,
                      style: _sans(
                        context,
                        13,
                        color: pal.muted,
                        w: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatScheduleTime(_minutesToTimeOfDay(schedule.startTimeMinutes), use24HourTime: use24)} - '
                      '${formatScheduleTime(_minutesToTimeOfDay(schedule.endTimeMinutes), use24HourTime: use24)}',
                      style: _serif(context, 20, color: pal.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.t.tapToEdit,
                      style: _sans(context, 11, color: pal.muted),
                    ),
                  ],
                ),
              ),
              Switch(
                value: schedule.enabled,
                activeThumbColor: pal.onPrimary,
                activeTrackColor: pal.primary,
                onChanged: (enabled) {
                  modeScheduleService.setEnabled(schedule.id, enabled);
                },
              ),
              if (isEditing)
                IconButton(
                  tooltip: 'Delete schedule',
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Delete schedule'),
                        content: Text(
                          'Are you sure you want to delete '
                          '${schedule.name.isNotEmpty ? schedule.name : 'this schedule'}?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () {
                              Navigator.pop(dialogContext, false);
                            },
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(dialogContext, true);
                            },
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );

                    if (confirmed == true) {
                      modeScheduleService.deleteSchedule(schedule.id);
                    }
                  },
                  icon: Icon(Icons.delete_outline, color: pal.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ModeScheduleChecklist extends StatelessWidget {
  final ModeSchedule schedule;
  final String occurrenceKey;
  final bool interactive;
  final bool initiallyExpanded;

  const ModeScheduleChecklist({
    super.key,
    required this.schedule,
    required this.occurrenceKey,
    this.interactive = true,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    return ListenableBuilder(
      listenable: modeScheduleService,
      builder: (context, _) {
        final occurrence = modeScheduleService.occurrenceFor(occurrenceKey);
        final completed = modeScheduleService.completedTasksFor(occurrenceKey);
        final tasks = occurrence?.tasks ?? schedule.tasks;
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          decoration: BoxDecoration(
            color: pal.card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: ExpansionTile(
            key: PageStorageKey('checklist-$occurrenceKey'),
            initiallyExpanded: initiallyExpanded,
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text(context.t.yourChecklist),
            subtitle: Text(
              context.t.tasksChecked(completed.length, tasks.length),
            ),
            children: [
              for (final task in tasks)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: completed.contains(task.id),
                  title: Text(
                    task.title,
                    style: _sans(context, 13, color: pal.text).copyWith(
                      decoration: completed.contains(task.id)
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  subtitle: Text(
                    context.t.estimatedMinutes(task.durationMinutes),
                    style: _sans(context, 11, color: pal.muted),
                  ),
                  onChanged: interactive
                      ? (value) => modeScheduleService.setTaskCompleted(
                          occurrenceKey: occurrenceKey,
                          taskId: task.id,
                          completed: value ?? false,
                        )
                      : null,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Zelfde kaart als in Focus, maar zonder schakelaar en prullenbak.
/// Wordt op het Today-scherm gebruikt, zodat beide schermen gelijk ogen.
class ModeScheduleSummaryTile extends StatelessWidget {
  final ModeSchedule schedule;
  final VoidCallback onTap;

  const ModeScheduleSummaryTile({
    super.key,
    required this.schedule,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    final use24 = timeFormatController.value;
    final when = schedule.repeatWeekly
        ? _formatWeekdays(schedule.weekdays, context.t)
        : _datesText(context.t, schedule.dates);

    return Material(
      color: pal.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (schedule.name.isNotEmpty) ...[
                      Text(
                        schedule.name,
                        style: _serif(context, 22, color: pal.text),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      '${context.t.modeName(schedule.modeId.value)} · $when',
                      style: _sans(
                        context,
                        13,
                        color: pal.muted,
                        w: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatScheduleTime(_minutesToTimeOfDay(schedule.startTimeMinutes), use24HourTime: use24)} - '
                      '${formatScheduleTime(_minutesToTimeOfDay(schedule.endTimeMinutes), use24HourTime: use24)}',
                      style: _serif(context, 20, color: pal.text),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: pal.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleFormSheet extends StatefulWidget {
  final ModeId modeId;
  final ModeSchedule? schedule;
  final ModePalette pal;
  final bool tasksOnly;

  const _ScheduleFormSheet({
    required this.modeId,
    this.schedule,
    required this.pal,
    this.tasksOnly = false,
  });

  @override
  State<_ScheduleFormSheet> createState() => _ScheduleFormSheetState();
}

class _ScheduleFormSheetState extends State<_ScheduleFormSheet> {
  late Set<int> _weekdays;
  late Set<String> _dates;
  late bool _repeatWeekly;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late DateTime _calendarDate;
  late final TextEditingController _nameController;
  late List<ModeTask> _tasks;

  @override
  void initState() {
    super.initState();

    final now = DateTime.now();
    final schedule = widget.schedule;
    _nameController = TextEditingController(text: schedule?.name ?? '');
    _tasks = schedule?.tasks.isNotEmpty == true
        ? [...schedule!.tasks]
        : presetsForMode(widget.modeId);
    _dates = schedule?.dates.toSet() ?? <String>{};
    _repeatWeekly = schedule?.repeatWeekly ?? true;
    _calendarDate = now;

    if (schedule != null) {
      _weekdays = schedule.weekdays.toSet();
      _startTime = _minutesToTimeOfDay(schedule.startTimeMinutes);
      _endTime = _minutesToTimeOfDay(schedule.endTimeMinutes);
      return;
    }

    _weekdays = {now.weekday};
    _startTime = TimeOfDay(hour: now.hour, minute: 0);
    _endTime = TimeOfDay(hour: (now.hour + 1) % 24, minute: 0);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickStartTime() async {
    final selected = await _showScheduleTimePicker(
      context: context,
      title: context.t.startTime,
      initialTime: _startTime,
    );
    if (selected == null) return;
    setState(() => _startTime = selected);
  }

  Future<void> _pickEndTime() async {
    final selected = await _showScheduleTimePicker(
      context: context,
      title: context.t.endTime,
      initialTime: _endTime,
    );
    if (selected == null) return;
    setState(() => _endTime = selected);
  }

  List<int> get _weekdayOrder {
    final firstWeekday = weekStartController.value
        ? DateTime.sunday
        : DateTime.monday;
    return List.generate(7, (index) => (firstWeekday + index - 1) % 7 + 1);
  }

  void _toggleWeekday(int weekday) {
    setState(() {
      if (!_weekdays.remove(weekday)) _weekdays.add(weekday);
    });
  }

  void _toggleDate(DateTime date) {
    setState(() {
      final key = _dateKey(date);
      if (!_dates.remove(key)) _dates.add(key);
    });
  }

  void _save() {
    final startTimeMinutes = _timeOfDayToMinutes(_startTime);
    final endTimeMinutes = _timeOfDayToMinutes(_endTime);
    final name = _nameController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Give your focus a name.')));
      return;
    }

    if ((_repeatWeekly && _weekdays.isEmpty) ||
        (!_repeatWeekly && _dates.isEmpty)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.t.chooseAtLeastOneDay)));
      return;
    }

    if (startTimeMinutes == endTimeMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.t.chooseDifferentStartEndTimes)),
      );
      return;
    }

    if (_tasks.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.t.addAtLeastOneTask)));
      return;
    }

    if (_tasks.any((task) => task.durationMinutes > _scheduleMinutes)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.t.taskDurationLimit(_scheduleMinutes))),
      );
      return;
    }

    Navigator.pop(
      context,
      _ScheduleFormResult(
        name: name,
        dates: _dates.toList()..sort(),
        repeatWeekly: _repeatWeekly,
        weekdays: _weekdays.toList()..sort(),
        startTimeMinutes: startTimeMinutes,
        endTimeMinutes: endTimeMinutes,
        tasks: List.unmodifiable(_tasks),
      ),
    );
  }

  int get _scheduleMinutes {
    final minutes =
        (_timeOfDayToMinutes(_endTime) - _timeOfDayToMinutes(_startTime)) %
        (24 * 60);
    return minutes == 0 ? 24 * 60 : minutes;
  }

  Future<void> _editTask({ModeTask? task}) async {
    if (task == null &&
        _tasks.length >= ModeScheduleService.maxTasksPerSchedule) {
      return;
    }
    final result = await showModalBottomSheet<ModeTask>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => _TaskEditorSheet(
        task: task,
        pal: widget.pal,
        maxDurationMinutes: _scheduleMinutes,
      ),
    );
    if (result == null) return;

    setState(() {
      if (task == null) {
        _tasks.add(result);
      } else {
        final index = _tasks.indexOf(task);
        if (index != -1) _tasks[index] = result;
      }
    });
  }

  Widget _tasksSection(ModePalette pal) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.t.modeTasks,
                style: _sans(context, 13, color: pal.muted, w: FontWeight.w600),
              ),
            ),
            TextButton.icon(
              onPressed: () => _editTask(),
              icon: const Icon(Icons.add, size: 18),
              label: Text(context.t.addTask),
            ),
          ],
        ),
        if (_tasks.isEmpty)
          Text(
            context.t.noTasksYet,
            style: _sans(context, 12, color: pal.muted),
          )
        else
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              context.t.reorderTasksHint,
              style: _sans(context, 12, color: pal.muted),
            ),
          ),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: (oldIndex, newIndex) => setState(() {
            _tasks.insert(newIndex, _tasks.removeAt(oldIndex));
          }),
          children: [
            for (var index = 0; index < _tasks.length; index++)
              ReorderableDelayedDragStartListener(
                key: ValueKey(_tasks[index].id),
                index: index,
                child: Builder(
                  builder: (context) {
                    final task = _tasks[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: pal.card,
                        borderRadius: BorderRadius.circular(16),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          title: Text(
                            task.title,
                            style: _sans(
                              context,
                              14,
                              color: pal.text,
                              w: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            context.t.estimatedMinutes(task.durationMinutes),
                            style: _sans(context, 11, color: pal.muted),
                          ),
                          onTap: () => _editTask(task: task),
                          trailing: IconButton(
                            tooltip: context.t.removeTask,
                            onPressed: () => setState(() {
                              _tasks.remove(task);
                            }),
                            icon: Icon(Icons.delete_outline, color: pal.muted),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _timeTile(String label, TimeOfDay time, VoidCallback onTap) {
    final pal = widget.pal;
    return Expanded(
      child: Material(
        color: pal.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: _sans(context, 12, color: pal.muted)),
                const SizedBox(height: 4),
                Text(
                  formatScheduleTime(
                    time,
                    use24HourTime: timeFormatController.value,
                  ),
                  style: _serif(context, 24, color: pal.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _weekdayCircles(ModePalette pal) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final weekday in _weekdayOrder)
          GestureDetector(
            onTap: () => _toggleWeekday(weekday),
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _weekdays.contains(weekday)
                    ? pal.primary
                    : Colors.transparent,
                border: Border.all(
                  color: _weekdays.contains(weekday) ? pal.primary : pal.line,
                ),
              ),
              child: Text(
                context.t.weekdayShort[weekday - 1].characters.first
                    .toUpperCase(),
                style: _sans(
                  context,
                  12,
                  color: _weekdays.contains(weekday) ? pal.onPrimary : pal.text,
                  w: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _calendar(ModePalette pal) {
    final order = _weekdayOrder;
    final monthStart = DateTime(_calendarDate.year, _calendarDate.month, 1);
    final leading = (monthStart.weekday - order.first + 7) % 7;
    final daysInMonth = DateTime(
      _calendarDate.year,
      _calendarDate.month + 1,
      0,
    ).day;

    final cells = <Widget>[
      for (var i = 0; i < leading; i++) const SizedBox.shrink(),
      for (var day = 1; day <= daysInMonth; day++)
        Builder(
          builder: (context) {
            final date = DateTime(_calendarDate.year, _calendarDate.month, day);
            final selected = _dates.contains(_dateKey(date));
            final isToday = DateUtils.isSameDay(date, DateTime.now());
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _toggleDate(date),
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? pal.primary : Colors.transparent,
                    border: Border.all(
                      color: selected || isToday
                          ? pal.primary
                          : Colors.transparent,
                    ),
                  ),
                  child: Text(
                    '$day',
                    style: _serif(
                      context,
                      18,
                      color: selected ? pal.onPrimary : pal.text,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${context.t.months[_calendarDate.month - 1]} ${_calendarDate.year}',
                style: _serif(context, 20, color: pal.text),
              ),
            ),
            IconButton(
              onPressed: () => setState(() {
                _calendarDate = DateTime(
                  _calendarDate.year,
                  _calendarDate.month - 1,
                  1,
                );
              }),
              icon: Icon(Icons.chevron_left, color: pal.muted),
            ),
            IconButton(
              onPressed: () => setState(() {
                _calendarDate = DateTime(
                  _calendarDate.year,
                  _calendarDate.month + 1,
                  1,
                );
              }),
              icon: Icon(Icons.chevron_right, color: pal.muted),
            ),
          ],
        ),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 7,
          childAspectRatio: 1.15,
          children: [
            for (final weekday in order)
              Center(
                child: Text(
                  context.t.weekdayShort[weekday - 1].characters.first
                      .toUpperCase(),
                  style: _sans(
                    context,
                    11,
                    color: pal.muted,
                    w: FontWeight.w700,
                  ),
                ),
              ),
            ...cells,
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _dates.isEmpty
              ? context.t.chooseCalendarDates
              : '${context.t.chosenCalendarDates}: ${_datesText(context.t, _dates.toList())}',
          style: _sans(context, 12, color: pal.muted),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = widget.pal;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return ListenableBuilder(
      listenable: Listenable.merge([timeFormatController, weekStartController]),
      builder: (context, _) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: pal.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.tasksOnly
                    ? context.t.editTasks
                    : widget.schedule == null
                    ? context.t.planMode(
                        context.t.modeName(widget.modeId.value),
                      )
                    : context.t.editMode(
                        context.t.modeName(widget.modeId.value),
                      ),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 14),
              if (!widget.tasksOnly) ...[
                Text(
                  context.t.scheduleName,
                  style: _sans(
                    context,
                    13,
                    color: pal.muted,
                    w: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 30,
                  style: _sans(context, 15, color: pal.text),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: context.t.scheduleNameHint,
                    hintStyle: _sans(context, 15, color: pal.muted),
                    filled: true,
                    fillColor: pal.card,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  context.t.scheduleDaysTitle,
                  style: _sans(
                    context,
                    13,
                    color: pal.muted,
                    w: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                if (_repeatWeekly) _weekdayCircles(pal) else _calendar(pal),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.t.repeatWeekly,
                            style: _sans(
                              context,
                              14,
                              color: pal.text,
                              w: FontWeight.w600,
                            ),
                          ),
                          Text(
                            context.t.repeatWeeklyDescription,
                            style: _sans(context, 11, color: pal.muted),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _repeatWeekly,
                      activeThumbColor: pal.onPrimary,
                      activeTrackColor: pal.primary,
                      onChanged: (value) => setState(() {
                        _repeatWeekly = value;
                        if (_repeatWeekly) _dates.clear();
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _timeTile(context.t.from, _startTime, _pickStartTime),
                    const SizedBox(width: 12),
                    _timeTile(context.t.to, _endTime, _pickEndTime),
                  ],
                ),
                const SizedBox(height: 18),
              ] else ...[
                Text(
                  widget.schedule!.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(context.t.futureTasksHint),
                const SizedBox(height: 16),
              ],
              _tasksSection(pal),
              const SizedBox(height: 18),
              _PillButton(
                label: widget.tasksOnly
                    ? context.t.saveTasks
                    : widget.schedule == null
                    ? context.t.saveSchedule
                    : context.t.updateSchedule,
                onTap: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleFormResult {
  final String name;
  final List<String> dates;
  final bool repeatWeekly;
  final List<int> weekdays;
  final int startTimeMinutes;
  final int endTimeMinutes;
  final List<ModeTask> tasks;

  const _ScheduleFormResult({
    required this.name,
    required this.dates,
    required this.repeatWeekly,
    required this.weekdays,
    required this.startTimeMinutes,
    required this.endTimeMinutes,
    required this.tasks,
  });
}

class _TaskEditorSheet extends StatefulWidget {
  final ModeTask? task;
  final ModePalette pal;
  final int maxDurationMinutes;

  const _TaskEditorSheet({
    this.task,
    required this.pal,
    required this.maxDurationMinutes,
  });

  @override
  State<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<_TaskEditorSheet> {
  late final TextEditingController _titleController;
  late int _duration;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.task?.title ?? '');
    _duration = widget.task?.durationMinutes ?? 10;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _save() {
    final title = _titleController.text.trim();
    if (title.isEmpty || _duration < 1 || _duration > widget.maxDurationMinutes)
      return;
    Navigator.pop(
      context,
      ModeTask(
        id:
            widget.task?.id ??
            'custom-${DateTime.now().microsecondsSinceEpoch}',
        title: title,
        description: widget.task?.description ?? '',
        durationMinutes: _duration,
        isPreset: widget.task?.isPreset ?? false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = widget.pal;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.task == null ? context.t.addTask : context.t.editTask,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _titleController,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: context.t.taskName,
                filled: true,
                fillColor: pal.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              tileColor: pal.card,
              title: Text(context.t.taskDuration),
              subtitle: Text(
                '$_duration ${context.t.minutesLabel.toLowerCase()}',
              ),
              trailing: const Icon(Icons.expand_more),
              onTap: () async {
                FocusScope.of(context).unfocus();
                final selected = await _showScheduleTimePicker(
                  context: context,
                  title: context.t.taskDuration,
                  initialTime: TimeOfDay(
                    hour: _duration ~/ 60,
                    minute: _duration % 60,
                  ),
                  duration: true,
                  maxDurationMinutes: widget.maxDurationMinutes,
                );
                if (selected != null && mounted) {
                  setState(
                    () => _duration = selected.hour * 60 + selected.minute,
                  );
                }
              },
            ),
            const SizedBox(height: 8),
            Text(
              context.t.taskDurationLimit(widget.maxDurationMinutes),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: _duration > widget.maxDurationMinutes
                    ? Theme.of(context).colorScheme.error
                    : pal.muted,
              ),
            ),
            const SizedBox(height: 18),
            _PillButton(label: context.t.saveTask, onTap: _save),
          ],
        ),
      ),
    );
  }
}

String _dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String _datesText(AppStrings t, List<String> dates) {
  final grouped = <String, List<int>>{};
  for (final value in dates) {
    final parts = value.split('-');
    if (parts.length != 3) continue;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) continue;
    grouped.putIfAbsent('$year-$month', () => []).add(day);
  }

  final groups = grouped.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return groups
      .map((entry) {
        final parts = entry.key.split('-');
        final year = int.parse(parts[0]);
        final month = int.parse(parts[1]);
        final days = [...entry.value]..sort();
        return '${days.join(', ')} ${t.monthsShort[month - 1]} $year';
      })
      .join(' • ');
}

Future<TimeOfDay?> _showScheduleTimePicker({
  required BuildContext context,
  required String title,
  required TimeOfDay initialTime,
  bool duration = false,
  int? maxDurationMinutes,
}) {
  return showModalBottomSheet<TimeOfDay>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => _scaled(
      sheetContext,
      _ScrollableTimePickerSheet(
        title: title,
        initialTime: initialTime,
        duration: duration,
        maxDurationMinutes: maxDurationMinutes,
      ),
    ),
  );
}

class _ScrollableTimePickerSheet extends StatefulWidget {
  final String title;
  final TimeOfDay initialTime;
  final bool duration;
  final int? maxDurationMinutes;

  const _ScrollableTimePickerSheet({
    required this.title,
    required this.initialTime,
    this.duration = false,
    this.maxDurationMinutes,
  });

  @override
  State<_ScrollableTimePickerSheet> createState() =>
      _ScrollableTimePickerSheetState();
}

class _ScrollableTimePickerSheetState
    extends State<_ScrollableTimePickerSheet> {
  late int _hour; // 0-23 in 24-hour mode, 0-11 in 12-hour mode
  late int _minute;
  late bool _isPm;

  @override
  void initState() {
    super.initState();
    final t = widget.initialTime;
    _minute = t.minute;
    _isPm = t.hour >= 12;
    _hour = widget.duration || timeFormatController.value
        ? t.hour
        : t.hour % 12;
  }

  TimeOfDay get _selectedTime {
    if (widget.duration || timeFormatController.value) {
      return TimeOfDay(hour: _hour, minute: _minute);
    }
    return TimeOfDay(hour: _hour + (_isPm ? 12 : 0), minute: _minute);
  }

  Widget _periodChip(String label, bool pm, ModePalette pal) {
    final selected = _isPm == pm;
    return GestureDetector(
      onTap: () => setState(() => _isPm = pm),
      child: Container(
        width: 56,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? pal.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: selected ? pal.primary : pal.line),
        ),
        child: Text(
          label,
          style: _sans(
            context,
            13,
            color: selected ? pal.onPrimary : pal.text,
            w: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);
    final use24 = widget.duration || timeFormatController.value;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: pal.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(
              context.t.scrollTimeHint,
              style: _sans(context, 12, color: pal.muted),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 18),
              decoration: BoxDecoration(
                color: pal.hero,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TimeStepper(
                    value: _hour,
                    max: use24 ? 23 : 11,
                    label: context.t.hour.toLowerCase(),
                    format: use24
                        ? null
                        : (v) => (v == 0 ? 12 : v).toString().padLeft(2, '0'),
                    onChanged: (v) => setState(() => _hour = v),
                  ),
                  const _Colon(),
                  _TimeStepper(
                    value: _minute,
                    max: 59,
                    label: context.t.minute.toLowerCase(),
                    onChanged: (v) => setState(() => _minute = v),
                  ),
                  if (!use24) ...[
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 50),
                      child: Column(
                        children: [
                          _periodChip('AM', false, pal),
                          const SizedBox(height: 8),
                          _periodChip('PM', true, pal),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (widget.duration &&
                _selectedTime.hour == 0 &&
                _selectedTime.minute == 0)
              Semantics(
                liveRegion: true,
                child: Text(
                  context.t.taskDurationMinimum,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (widget.maxDurationMinutes != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  context.t.taskDurationLimit(widget.maxDurationMinutes!),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color:
                        _selectedTime.hour * 60 + _selectedTime.minute >
                            widget.maxDurationMinutes!
                        ? Theme.of(context).colorScheme.error
                        : pal.muted,
                  ),
                ),
              ),
            _PillButton(
              label: widget.duration
                  ? '${context.t.saveTask} · ${_selectedTime.hour * 60 + _selectedTime.minute} ${context.t.minutesLabel.toLowerCase()}'
                  : 'Save ${formatScheduleTime(_selectedTime, use24HourTime: use24)}',
              onTap: () {
                if (widget.duration &&
                    _selectedTime.hour == 0 &&
                    _selectedTime.minute == 0) {
                  return;
                }
                if (widget.maxDurationMinutes != null &&
                    _selectedTime.hour * 60 + _selectedTime.minute >
                        widget.maxDurationMinutes!)
                  return;
                Navigator.pop(context, _selectedTime);
              },
            ),
          ],
        ),
      ),
    );
  }
}

int _timeOfDayToMinutes(TimeOfDay time) {
  return time.hour * 60 + time.minute;
}

TimeOfDay _minutesToTimeOfDay(int minutesAfterMidnight) {
  return TimeOfDay(
    hour: minutesAfterMidnight ~/ 60,
    minute: minutesAfterMidnight % 60,
  );
}

String _formatWeekdays(List<int> weekdays, AppStrings t) {
  if (weekdays.length == 7) return t.everyDay;

  if (_sameWeekdays(weekdays, [1, 2, 3, 4, 5])) return t.scheduleWeekdays;

  if (_sameWeekdays(weekdays, [6, 7])) return t.scheduleWeekends;

  return weekdays.map((day) => t.weekdayShort[day - 1]).join(', ');
}

bool _sameWeekdays(List<int> weekdays, List<int> expected) {
  final sortedWeekdays = [...weekdays]..sort();

  if (sortedWeekdays.length != expected.length) return false;

  for (var index = 0; index < expected.length; index += 1) {
    if (sortedWeekdays[index] != expected[index]) return false;
  }

  return true;
}

/// Stopping a running timer takes a deliberate choice: the stop button in the
/// dialog unlocks after a few seconds.
Future<void> confirmStopTimer(
  BuildContext context,
  FocusTimerService timer,
) async {
  final t = context.t;

  final stop = await showCooldownConfirm(
    context,
    title: t.stopSessionTitle,
    message: t.stopSessionMessage(timer.elapsed.inMinutes),
    keepLabel: t.keepGoing,
    stopCountdownLabel: t.stopIn,
    stopLabel: t.stop,
  );

  if (stop == true && !timer.hasEnded) timer.cancelTimer();
}

class _ActiveTimerCard extends StatelessWidget {
  const _ActiveTimerCard();

  @override
  Widget build(BuildContext context) {
    final timer = FocusTimerService.instance;

    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        final pal = ModePalette.of(context);
        final t = context.t;

        final totalMs = timer.selectedDuration.inMilliseconds;
        // A full ring when finished, so it matches the check mark.
        final progress = timer.hasEnded
            ? 1.0
            : (totalMs == 0 ? 0.0 : timer.remaining.inMilliseconds / totalMs);

        return SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              const SizedBox(height: 12),
              SizedBox(
                width: 290,
                height: 290,
                child: CustomPaint(
                  painter: _TimerRingPainter(
                    progress: progress.clamp(0.0, 1.0),
                    color: pal.primary,
                    track: pal.line,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // When the time is up the countdown turns into a check mark.
                        if (timer.hasEnded)
                          Icon(
                            Icons.check_rounded,
                            size: 96,
                            color: pal.primary,
                          )
                        else
                          Text(
                            _clockText(timer.remaining),
                            style: _serif(context, 54, color: pal.text),
                          ),
                        if (!timer.hasEnded) ...[
                          const SizedBox(height: 6),
                          Text(
                            timer.isPaused
                                ? 'Paused'
                                : 'Ends at ${formatEndTime(DateTime.now().add(timer.remaining))}',
                            style: _sans(context, 13, color: pal.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 48),
              if (timer.hasEnded)
                Text(
                  t.timerEnded,
                  textAlign: TextAlign.center,
                  style: _serif(context, 22, color: pal.text),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: _PillButton(
                        label: t.cancel,
                        filled: false,
                        onTap: () => confirmStopTimer(context, timer),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _PillButton(
                        label: timer.isPaused ? t.resume : t.pause,
                        onTap: timer.isPaused
                            ? timer.resumeTimer
                            : timer.pauseTimer,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color color, track;
  const _TimerRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide / 2) - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = track,
    );
    canvas.drawArc(
      rect,
      -1.5707963267948966,
      6.283185307179586 * progress,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

String _clockText(Duration duration) {
  final totalSeconds = (duration.inMilliseconds / 1000).ceil();
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

String formatRemaining(Duration duration) {
  final totalSeconds = (duration.inMilliseconds / 1000).ceil();

  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;

  return '${hours.toString().padLeft(2, '0')}:'
      '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

String formatEndTime(DateTime time) {
  String hours = time.hour.toString().padLeft(2, '0');
  String minutes = time.minute.toString().padLeft(2, '0');

  return '$hours:$minutes';
}

class _FocusHistorySection extends StatelessWidget {
  const _FocusHistorySection();

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _when(DateTime d) {
    final now = DateTime.now();
    final time = formatEndTime(d);
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today, $time';
    if (diff == 1) return 'Yesterday, $time';
    return '${d.day} ${_months[d.month - 1]}, $time';
  }

  String _length(int seconds) {
    final m = seconds ~/ 60;
    final h = m ~/ 60;
    if (h > 0) return '$h h ${m % 60} min';
    if (m > 0) return '$m min';
    return '$seconds sec';
  }

  /// Starts the part that was left when the session was stopped early.
  void _resume(FocusSession session) {
    final timer = FocusTimerService.instance;
    if (timer.timerStarted) return;

    timer.startWithDuration(
      Duration(seconds: session.remainingSeconds),
      modeId: ModeId.focus,
      continuing: session,
    );
  }

  /// Deleting needs a 5 second wait, so it is never an accidental tap.
  Future<void> _confirmDelete(
    BuildContext context,
    FocusSession session,
  ) async {
    final ok = await showCooldownConfirm(
      context,
      title: 'Delete this session?',
      message: 'This stopped session will be removed from your history.',
      keepLabel: 'Keep it',
      stopCountdownLabel: (seconds) => 'Delete in $seconds',
      stopLabel: 'Delete',
    );
    if (ok == true) await focusHistoryService.remove(session);
  }

  /// One history line: time and date on the left, one small icon button per
  /// action on the right. Stopped sessions get a thin progress bar.
  Widget _row(BuildContext context, ModePalette pal, FocusSession session) {
    final planned = session.plannedSeconds;
    final stopped = !session.completed;
    // A session that was already continued is finished business: no bar,
    // no "time left", just a small note.
    final showBar =
        stopped && !session.resumed && planned != null && planned > 0;
    final left = session.resumed
        ? ' · resumed'
        : (session.remainingSeconds > 0
              ? ' · ${context.t.timeLeftShort(_length(session.remainingSeconds))}'
              : '');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: _length(session.seconds),
                    style: _serif(context, 20, color: pal.text),
                    children: [
                      if (stopped && planned != null)
                        TextSpan(
                          text: ' of ${_length(planned)}',
                          style: _sans(context, 13, color: pal.muted),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  stopped
                      ? '${_when(session.endedAt)}$left'
                      : _when(session.endedAt),
                  style: _sans(context, 12, color: pal.muted),
                ),
                if (showBar) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: (session.seconds / planned).clamp(0.0, 1.0),
                      minHeight: 3,
                      color: pal.primary,
                      backgroundColor: pal.line,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          if (!stopped)
            Icon(Icons.check_circle_outline, size: 22, color: pal.primary)
          else ...[
            if (session.canResume) ...[
              _RoundIconButton(
                icon: Icons.play_arrow_rounded,
                tooltip: context.t.resume,
                filled: true,
                onTap: () => _resume(session),
              ),
              const SizedBox(width: 8),
            ],
            _RoundIconButton(
              icon: Icons.delete_outline,
              tooltip: 'Delete',
              onTap: () => _confirmDelete(context, session),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);

    return ListenableBuilder(
      listenable: focusHistoryService,
      builder: (context, _) {
        final all = focusHistoryService.sessions;
        final items = all.take(5).toList();

        final now = DateTime.now();
        final todaySeconds = all
            .where(
              (s) =>
                  s.endedAt.year == now.year &&
                  s.endedAt.month == now.month &&
                  s.endedAt.day == now.day,
            )
            .fold<int>(0, (sum, s) => sum + s.seconds);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Focus History', style: _serif(context, 24, color: pal.text)),
            const SizedBox(height: 2),
            Text(
              all.isEmpty
                  ? 'Your finished sessions will show up here.'
                  : 'Focused today: ${_length(todaySeconds)}',
              style: _sans(context, 13, color: pal.muted),
            ),
            const SizedBox(height: 14),
            if (items.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: pal.card,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'No focus sessions yet.',
                  style: _sans(context, 13, color: pal.muted),
                ),
              )
            else
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: pal.card,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 18,
                          endIndent: 18,
                          color: pal.line,
                        ),
                      _row(context, pal, items[i]),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool filled;
  final VoidCallback onTap;

  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ModePalette.of(context);

    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? pal.primary : Colors.transparent,
            border: filled ? null : Border.all(color: pal.line),
          ),
          child: Icon(
            icon,
            size: 20,
            color: filled ? pal.onPrimary : pal.muted,
          ),
        ),
      ),
    );
  }
}
