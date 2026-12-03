import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';
import '../../app/session.dart';

/// Tells the person that the new account is ready and what comes next. True when they pressed the button.
Future<bool> showAccountCreated(BuildContext context, SessionSnapshot session) async {
  final (message, button) = switch (session.kind) {
    UserKind.patient when session.needsDetails => (
      'You are now logged in. Add your basic information next so you can book an appointment.',
      'Continue',
    ),
    UserKind.inactiveStaff => (
      'An RHU admin must approve it and set your role before you can work. Log in again after that.',
      'OK',
    ),
    _ => ('You are now logged in.', 'Continue'),
  };
  final seen = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      icon: Icon(Icons.check_circle_outline, size: 40, color: Theme.of(c).colorScheme.primary),
      title: Text(context.tr('Account created successfully'), textAlign: TextAlign.center),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Text(context.tr(message), textAlign: TextAlign.center),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          key: const Key('account-created-ok'),
          autofocus: true,
          onPressed: () => Navigator.pop(c, true),
          child: Text(context.tr(button)),
        ),
      ],
    ),
  );
  return seen ?? false;
}
