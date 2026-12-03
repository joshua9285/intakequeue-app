import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';

/// Family members (Fig. 6, roadmap J7). Owner: Jane Arianne A. Gaela.
///
/// The people under this login: the account holder and dependents who share the phone,
/// each with their own patient number. Dependents are added and edited on their own pages.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key, required this.source});

  final PatientPortalSource source;

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  List<Person>? _people;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final people = await widget.source.family();
      if (mounted) setState(() => _people = people);
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Your family members could not be loaded. Check your internet connection.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final today = rhuToday();
    final people = _people;
    return PatientPage(
      title: context.tr('Family members'),
      subtitle: context.tr('People who share this login, each with their own patient number.'),
      sample: widget.source.isSample,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => context.go(Routes.patientFamilyNew),
            icon: const Icon(Icons.person_add_alt),
            label: Text(context.tr('Add a family member')),
          ),
        ),
        const SizedBox(height: 16),
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (people == null)
          const PageLoading()
        else ...[
          SectionCard(
            title: context.tr('People under this login'),
            children: [
              for (final p in people)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(p.fullName, style: text.titleMedium),
                          Text(
                            [p.relationshipLabel, p.ageGroupOn(today)].where((e) => e.isNotEmpty).join(' · '),
                            style: text.bodyLarge,
                          ),
                          Text(
                            context.tr('Patient number {patientNo}', {'patientNo': p.patientNo}),
                            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            context.go(p.isHolder ? Routes.patientProfile : Routes.patientFamilyEdit(p.id)),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(p.isHolder ? context.tr('Edit my profile') : context.tr('Edit')),
                      ),
                    ],
                  ),
                ),
              Text(
                context.tr('If someone is registered twice, the RHU admin checks it. Records are never merged automatically.'),
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
