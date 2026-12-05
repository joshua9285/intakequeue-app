import 'package:material_ui/material_ui.dart';

import 'record_editor.dart';

/// Puts the Esc key back on an admin dialog.
///
/// Admin dialogs ignore a click beside them (`barrierDismissible: false`) so typing is never lost by
/// accident. In Flutter that also switches off Esc. This widget closes the dialog on Esc, and first asks
/// "Discard your changes?" when [hasChanges] says something was typed. While [busy] says a save is running,
/// Esc does nothing: closing then would hide whether the save worked.
///
/// It answers the dismiss action that Esc already triggers, rather than catching the key itself, so an open
/// dropdown menu inside the dialog still closes first: the nearest dismiss action wins.
///
/// The dialog gets its own focus scope, which takes focus when it opens. When a field loses focus (after
/// Enter, or a click beside it) focus falls back to that scope, still inside this widget, so Esc keeps
/// working. A field that asks for autofocus still gets it.
class EscapeCloses extends StatelessWidget {
  const EscapeCloses({super.key, required this.child, this.hasChanges, this.busy});

  final Widget child;
  final bool Function()? hasChanges;
  final bool Function()? busy;

  Future<void> _close(BuildContext context) async {
    if (busy?.call() ?? false) return;
    final changed = hasChanges?.call() ?? false;
    if (changed &&
        !await confirmAction(
          context,
          'Discard your changes?',
          'What you typed in this form is not saved.',
          yes: 'Discard',
          danger: true,
        )) {
      return;
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: {DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => _close(context))},
    child: FocusScope(autofocus: true, child: child),
  );
}
