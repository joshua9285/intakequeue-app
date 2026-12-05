import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../../../core/widgets/paragraph.dart';

/// Privacy requests (Fig. 17). Owner: Jane Arianne A. Gaela.
///
/// Data Privacy Act (RA 10173) rights: withdraw consent, delete data, correct data or get a copy.
/// The patient explains the request here; the RHU admin verifies identity in person before anything
/// is done, and nothing is changed by sending the request alone. Requests of the family members the
/// account holder manages are included.
class PrivacyRequestsScreen extends StatefulWidget {
  const PrivacyRequestsScreen({super.key, required this.source});

  final PatientPortalSource source;

  @override
  State<PrivacyRequestsScreen> createState() => _PrivacyRequestsScreenState();
}

class _PrivacyRequestsScreenState extends State<PrivacyRequestsScreen> {
  static const _explain = {
    'withdraw_consent': 'You stop agreeing to the RHU collecting your data. The account is closed and nothing new is collected. Counts already made stay, without your name.',
    'erase_data':
        'Your personal details are removed. Only anonymous counts by barangay and service stay. This cannot be undone.',
    'correct_data': 'Something in your record is wrong. The front desk helps you correct it.',
    'copy_of_data': 'You get a copy of the basic information the RHU holds about you.',
  };

  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  List<Person>? _people;
  List<PrivacyRequest>? _requests;
  Person? _person;
  String? _type;
  String? _loadError, _sendError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final people = await widget.source.family();
      final requests = await widget.source.privacyRequests();
      if (!mounted) return;
      setState(() {
        _people = people;
        _requests = requests;
        _person ??= people.isEmpty ? null : people.first;
      });
    } on PortalException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) setState(() => _loadError = 'This page could not be loaded. Check your internet connection.');
    }
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final person = _person!, type = _type!;
    final serious = type == 'erase_data' || type == 'withdraw_consent';
    if (serious) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(context.tr('{v} for {firstName}?', {'v': privacyRequestTypes[type], 'firstName': person.firstName})),
          content: Text(context.tr('{v}\n\nThe RHU checks your identity first. Nothing happens until then.', {'v': _explain[type]})),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(context.tr('Go back'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(context.tr('Send request'))),
          ],
        ),
      );
      if (yes != true) return;
    }
    setState(() {
      _busy = true;
      _sendError = null;
    });
    try {
      final holder = _people!.firstWhere((p) => p.isHolder, orElse: () => person);
      await widget.source.submitPrivacyRequest(person: person, type: type, note: _note.text, holder: holder);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('Request sent. Please bring a valid ID to the RHU front desk.'))));
      _note.clear();
      setState(() => _type = null);
      await _load();
    } on PortalException catch (e) {
      if (mounted) setState(() => _sendError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _sendError = 'The request was not sent. Check your internet connection and try again.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return PatientPage(
      title: context.tr('Privacy requests'),
      subtitle: context.tr('Your rights under the Data Privacy Act of 2012 (RA 10173).'),
      sample: widget.source.isSample,
      children: [
        if (_loadError != null)
          PageError(_loadError!, onRetry: _load)
        else if (people == null || _requests == null)
          const PageLoading()
        else ...[
          SectionCard(
            title: context.tr('Make a request'),
            children: [
              Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (people.length > 1) ...[
                      AppDropdown<Person>(
                        label: context.tr('Who is it for?'),
                        value: _person,
                        items: [for (final p in people) (p, p.isHolder ? '${p.fullName} (you)' : p.fullName)],
                        onChanged: (v) => setState(() => _person = v),
                        validator: (v) => v == null ? translate('Choose who the request is for') : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                    AppDropdown<String>(
                      label: context.tr('What do you want to ask?'),
                      value: _type,
                      items: [for (final e in privacyRequestTypes.entries) (e.key, e.value)],
                      onChanged: (v) => setState(() => _type = v),
                      validator: (v) => v == null ? translate('Choose a request') : null,
                    ),
                    if (_type != null) ...[const SizedBox(height: 8), Paragraph(context.tr(_explain[_type]!), style: text.bodyLarge)],
                    const SizedBox(height: 14),
                    TextField(
                      controller: _note,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: context.tr('Note (optional)'),
                        helperText: context.tr('For example, what is wrong in your record.'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Paragraph(
                      context.tr('The RHU checks your identity at the front desk before doing anything. Bring a valid ID.'),
                      style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (_sendError != null) ...[
                      const SizedBox(height: 12),
                      PageBanner(_sendError!, icon: Icons.error_outline, color: scheme.error),
                    ],
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _busy ? null : _send,
                        child: Text(_busy ? context.tr('Sending…') : context.tr('Send request')),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SectionCard(
            title: context.tr('Your requests'),
            children: [
              if (_requests!.isEmpty)
                Paragraph(context.tr('You have not made a request.'), style: text.bodyLarge)
              else
                for (final r in _requests!)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${context.tr(r.typeLabel)} · ${r.personName}', style: text.titleMedium),
                    subtitle: Paragraph(
                      context.tr('Sent ${Fmt.date(r.requestedAt)}${r.notes == null ? '' : '\n${r.notes}'}'),
                      style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    isThreeLine: r.notes != null,
                    trailing: StatusPill(r.statusLabel, switch (r.statusLabel) {
                      'Done' => scheme.primary,
                      'Declined' => scheme.onSurfaceVariant,
                      _ => scheme.secondary,
                    }),
                  ),
            ],
          ),
        ],
      ],
    );
  }
}
