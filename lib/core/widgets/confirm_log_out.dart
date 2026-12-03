import 'package:material_ui/material_ui.dart';

import '../../app/session.dart';

/// Asks before logging out. Every "Log out" button uses this.
Future<void> confirmLogOut(BuildContext context) async {
  final session = SessionScope.of(context);
  final staff = session.snapshot.staff != null;
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Log out?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Text(
          staff
              ? 'Anything you have not saved on this page is lost. The queue is not affected.'
              : 'Anything you have not saved on this page is lost. Your appointments and queue number are kept.',
        ),
      ),
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(autofocus: true, onPressed: () => Navigator.pop(c, false), child: const Text('Stay logged in')),
        FilledButton.icon(
          key: const Key('confirm-log-out'),
          onPressed: () => Navigator.pop(c, true),
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
        ),
      ],
    ),
  );
  if (yes == true) await session.signOut();
}
