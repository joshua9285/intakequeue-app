import 'package:material_ui/material_ui.dart';

/// Asks for the reason a change is made (kept in the history). Null when cancelled.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String yes,
  String? note,
  String? hint,
}) async {
  final form = GlobalKey<FormState>();
  final reason = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null) ...[Text(note), const SizedBox(height: 16)],
              TextFormField(
                controller: reason,
                autofocus: true,
                decoration: InputDecoration(labelText: 'Reason', hintText: hint),
                validator: requiredReason,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(c, true);
          },
          child: Text(yes),
        ),
      ],
    ),
  );
  // Not disposed here: the dialog still uses the field while it closes. It is collected with it.
  return ok == true ? reason.text.trim() : null;
}

/// Asks for a number of minutes (a new estimate). Null when cancelled.
Future<int?> askMinutes(BuildContext context, {required String title, String? note}) async {
  final form = GlobalKey<FormState>();
  final minutes = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null) ...[Text(note), const SizedBox(height: 16)],
              TextFormField(
                controller: minutes,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Minutes from now', suffixText: 'min'),
                validator: (v) => minutesOrNull(v, required: true),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(c, true);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
  // Not disposed here: the dialog still uses the field while it closes.
  return ok == true ? int.tryParse(minutes.text.trim()) : null;
}

/// Asks the user to confirm an action. False when cancelled.
Future<bool> askConfirm(BuildContext context, {required String title, required String yes, String? note}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: note == null ? null : SizedBox(width: 420, child: Text(note)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

/// The database needs a reason of a few words for every correction.
String? requiredReason(String? v) => (v ?? '').trim().length < 3 ? 'A reason is required' : null;

/// Whole minutes from 1 to 720 (12 hours). Empty is allowed unless [required].
String? minutesOrNull(String? v, {bool required = false}) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return required ? 'Type the minutes' : null;
  final n = int.tryParse(t);
  if (n == null || n < 1 || n > 720) return 'Type whole minutes, 1 to 720';
  return null;
}
