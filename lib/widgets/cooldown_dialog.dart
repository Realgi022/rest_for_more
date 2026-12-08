import 'dart:async';

import 'package:flutter/material.dart';

/// Asks "are you sure?" before a session is stopped. The stop button stays
/// locked for a few seconds, so stopping can never be a reflex tap.
///
/// Returns true when the person chose to stop, false or null otherwise.
Future<bool?> showCooldownConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String keepLabel,
  required String Function(int secondsLeft) stopCountdownLabel,
  required String stopLabel,
  int seconds = 5,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CooldownDialog(
      title: title,
      message: message,
      keepLabel: keepLabel,
      stopCountdownLabel: stopCountdownLabel,
      stopLabel: stopLabel,
      seconds: seconds,
    ),
  );
}

class _CooldownDialog extends StatefulWidget {
  final String title;
  final String message;
  final String keepLabel;
  final String Function(int secondsLeft) stopCountdownLabel;
  final String stopLabel;
  final int seconds;

  const _CooldownDialog({
    required this.title,
    required this.message,
    required this.keepLabel,
    required this.stopCountdownLabel,
    required this.stopLabel,
    required this.seconds,
  });

  @override
  State<_CooldownDialog> createState() => _CooldownDialogState();
}

class _CooldownDialogState extends State<_CooldownDialog> {
  late int _left = widget.seconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _left = _left > 0 ? _left - 1 : 0);
      if (_left == 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locked = _left > 0;

    return AlertDialog(
      title: Text(widget.title),
      content: Text(widget.message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(widget.keepLabel),
        ),
        TextButton(
          onPressed: locked ? null : () => Navigator.pop(context, true),
          child: Text(
            locked ? widget.stopCountdownLabel(_left) : widget.stopLabel,
          ),
        ),
      ],
    );
  }
}
