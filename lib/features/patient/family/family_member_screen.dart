import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../core/constants.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../../../data/repositories/patient_repository.dart';
import '../widgets/person_form.dart';
import '../../../core/widgets/paragraph.dart';

/// Add a family member, or edit one (Fig. 6, roadmap J7). Owner: Jane Arianne A. Gaela.
///
/// Adding: the account holder agrees to the privacy notice on the member's behalf first, then enters
/// basic information only. A new minor's guardian is filled in from the account holder.
/// Editing: name and birthdate changes may need front-desk verification, so the page says so.
class FamilyMemberScreen extends StatefulWidget {
  const FamilyMemberScreen({super.key, required this.source, this.patientId});

  final PatientPortalSource source;

  /// Null to add a new member.
  final int? patientId;

  @override
  State<FamilyMemberScreen> createState() => _FamilyMemberScreenState();
}

class _FamilyMemberScreenState extends State<FamilyMemberScreen> {
  List<Person>? _people;
  List<Barangay>? _barangays;
  String? _loadError;
  bool _agreed = false, _declined = false;

  bool get _adding => widget.patientId == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final results = await Future.wait([widget.source.family(), widget.source.barangays()]);
      if (!mounted) return;
      setState(() {
        _people = results[0] as List<Person>;
        _barangays = results[1] as List<Barangay>;
        if (_barangays!.isEmpty) _loadError = 'The barangay list is empty. Please tell the RHU admin.';
      });
    } on PortalException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) setState(() => _loadError = 'This page could not be loaded. Check your internet connection.');
    }
  }

  void _back(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr(message))));
    context.go(Routes.patientFamily);
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    final holder = people?.where((p) => p.isHolder).firstOrNull;
    final member = _adding ? null : people?.where((p) => p.id == widget.patientId).firstOrNull;
    return PatientPage(
      title: _adding ? 'Add a family member' : 'Edit family member',
      subtitle: _adding ? 'Basic information only. No medical questions.' : member?.fullName,
      sample: widget.source.isSample,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go(Routes.patientFamily),
            icon: const Icon(Icons.arrow_back),
            label: Text(context.tr('Family members')),
          ),
        ),
        if (_loadError != null)
          PageError(_loadError!, onRetry: _load)
        else if (people == null || _barangays == null)
          const PageLoading()
        else if (!_adding && (member == null || member.isHolder))
          PageBanner(
            member == null ? 'This family member was not found.' : 'You edit your own details on Account.',
            icon: Icons.info_outline,
            action: TextButton(
              onPressed: () => context.go(member == null ? Routes.patientFamily : Routes.patientProfile),
              child: Text(member == null ? context.tr('Back to family members') : context.tr('Go to Account')),
            ),
          )
        else if (_declined)
          PageBanner(
            'Nothing was saved. They can still be served as a walk-in at the front desk.',
            icon: Icons.info_outline,
            action: TextButton(
              onPressed: () => context.go(Routes.patientFamily),
              child: Text(context.tr('Back to family members')),
            ),
          )
        else if (_adding && !_agreed)
          _consent(context)
        else
          SectionCard(
            title: _adding ? 'Their basic information' : 'Basic information',
            children: [
              PersonForm(
                barangays: _barangays!,
                initial: member,
                holder: holder,
                askRelationship: _adding,
                submitLabel: _adding ? 'Save family member' : 'Save changes',
                verifyNote: _adding ? null : 'Changing a name or birthdate may need front-desk verification.',
                onSubmit: (details) async {
                  if (_adding) {
                    await widget.source.addFamilyMember(details, consentBy: holder?.fullName ?? 'Account holder');
                  } else {
                    await widget.source.updatePerson(member!.id, details);
                  }
                  if (mounted) _back(_adding ? 'Family member added.' : 'Changes saved.');
                },
              ),
            ],
          ),
      ],
    );
  }

  /// The privacy notice comes before anything about the person is saved (RA 10173).
  Widget _consent(BuildContext context) => SectionCard(
    title: context.tr('Privacy notice'),
    children: [
      Paragraph(context.tr(AppText.consentNotice), style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: 8),
      Paragraph(
        context.tr('You are agreeing on their behalf, as their parent or guardian.'),
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          FilledButton(onPressed: () => setState(() => _agreed = true), child: Text(context.tr('I agree on their behalf'))),
          OutlinedButton(onPressed: () => setState(() => _declined = true), child: Text(context.tr('I do not agree'))),
        ],
      ),
    ],
  );
}
