import 'package:flutter/material.dart';

import '../localization/app_language.dart';

/// Tells the person that only one timer can run at a time.
Future<void> showBusyNotice(BuildContext context, {required String message}) {
  final t = context.t;

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.timerBusyTitle),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t.gotIt),
        ),
      ],
    ),
  );
}
