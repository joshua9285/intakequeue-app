import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../data/models/desk.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../../../core/widgets/paragraph.dart';

/// Search first, register only when not found: name (any part) and, to narrow it, the birthdate.
/// "New patient" appears only after a search, so the desk does not make duplicates.
class PatientFinder extends StatefulWidget {
  const PatientFinder({super.key, required this.source, required this.onPick, this.onNew});

  final DeskSource source;
  final ValueChanged<DeskPatient> onPick;

  /// Null hides "New patient" (for screens that only pick).
  final VoidCallback? onNew;

  @override
  State<PatientFinder> createState() => _PatientFinderState();
}

class _PatientFinderState extends State<PatientFinder> {
  final _name = TextEditingController();
  final _birthdate = TextEditingController();
  List<DeskPatient>? _found;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _birthdate.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Type a name or patient no.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final found = await widget.source.findPatients(_name.text, birthdate: Validators.parseDate(_birthdate.text));
      if (mounted) setState(() => _found = found);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final found = _found;
    final nameField = TextField(
      controller: _name,
      decoration: const InputDecoration(labelText: 'Name', hintText: 'Last name, first name or patient no.'),
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _search(),
    );
    final birthField = TextField(
      controller: _birthdate,
      decoration: const InputDecoration(labelText: 'Birthdate (optional)', hintText: 'YYYY-MM-DD'),
      onSubmitted: (_) => _search(),
    );
    final button = FilledButton.icon(
      onPressed: _busy ? null : _search,
      icon: const Icon(Icons.search),
      label: const Text('Search'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, size) => size.maxWidth >= 640
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 3, child: nameField),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: birthField),
                    const SizedBox(width: 12),
                    button,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [nameField, const SizedBox(height: 12), birthField, const SizedBox(height: 12), button],
                ),
        ),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!)],
        if (found != null) ...[
          const SizedBox(height: 16),
          Paragraph(
            found.isEmpty ? 'No patient found. Check the spelling, or register them as new.' : 'Tap the patient',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          for (final p in found)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text('${p.lastName}, ${p.firstName}', style: text.titleMedium),
                subtitle: Text([if (p.birthdate != null) Fmt.date(p.birthdate!), ?p.barangay, p.patientNo].join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.onPick(p),
              ),
            ),
          if (widget.onNew != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: widget.onNew,
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('New patient'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}
