import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../../../core/widgets/paragraph.dart';

/// Past visits (Fig. 2, roadmap J7). Owner: Jane Arianne A. Gaela.
///
/// Date, who, service, queue number and how each visit ended, for the account holder and the family.
/// Basic facts only: diagnosis, vitals and other clinical details are kept by the health staff
/// and are never shown on the patient site.
class PastVisitsScreen extends StatefulWidget {
  const PastVisitsScreen({super.key, required this.source});

  final PatientPortalSource source;

  @override
  State<PastVisitsScreen> createState() => _PastVisitsScreenState();
}

class _PastVisitsScreenState extends State<PastVisitsScreen> {
  List<PastVisit>? _visits;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final v = await widget.source.pastVisits();
      if (mounted) setState(() => _visits = v);
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Your visits could not be loaded. Check your internet connection.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final visits = _visits;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return PatientPage(
      title: context.tr('Past visits'),
      subtitle: context.tr('Visits of you and your family members, newest first.'),
      sample: widget.source.isSample,
      children: [
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (visits == null)
          const PageLoading()
        else if (visits.isEmpty)
          PageBanner(
            'No visits yet. After your first visit to the RHU it appears here.',
            icon: Icons.history,
            action: TextButton(
              onPressed: () => context.go(Routes.patientBook),
              child: Text(context.tr('Book an appointment')),
            ),
          )
        else
          SectionCard(
            title: '${visits.length} ${visits.length == 1 ? 'visit' : 'visits'}',
            children: [
              for (final v in visits) _visitTile(context, v, text, scheme),
              const Divider(),
              Paragraph(
                context.tr('Clinical details are kept by RHU health workers and are not shown here.'),
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
      ],
    );
  }

  /// One visit. The status sits beside the text on a wide screen and under it on a phone or with large text,
  /// where a side-by-side tile would run out of room (WCAG 1.4.4).
  Widget _visitTile(BuildContext context, PastVisit v, TextTheme text, ColorScheme scheme) {
    // The same colours as My appointments: green while the visit is going on, grey once it is over.
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final pill = StatusPill(v.statusLabel, v.status == 'active' ? colors.inService : colors.completed);
    final stacked = MediaQuery.sizeOf(context).width < 600 || MediaQuery.textScalerOf(context).scale(16) > 20;
    final detail = Paragraph(
      '${v.personName}${v.queueLabel == null ? '' : ' · ${context.tr('Queue {number}', {'number': v.queueLabel})}'}',
      style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
    );
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${Fmt.date(v.date)} · ${v.serviceName}', style: text.titleMedium),
      subtitle: stacked
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [detail, const SizedBox(height: 6), pill])
          : detail,
      trailing: stacked ? null : pill,
    );
  }
}
