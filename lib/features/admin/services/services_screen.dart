import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';

/// Services and routes (Fig. 16). Owner: Jane Arianne A. Gaela.
///
/// Services are the programs patients avail (consultation, prenatal, ...). The route of a service is the
/// ordered list of stations a patient passes through. Both are placeholders until RHU Luisiana confirms them,
/// so they live in the database and the admin edits them here (AGENTS.md).
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> with LookupLoader {
  @override
  AdminSource get lookupSource => widget.source;

  @override
  Map<String, List<String>> get lookupTables => const {
    'services': ['sort_order'],
    'stations': ['step_order'],
  };

  @override
  void initState() {
    super.initState();
    loadLookups();
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      source: widget.source,
      title: 'Services and routes',
      subtitle: 'The programs patients can avail and the stations each one passes through. To be confirmed with RHU Luisiana.',
      children: [
        if (lookupError != null)
          PageError(lookupError!, onRetry: loadLookups)
        else if (lookups == null)
          const PageLoading()
        else ...[
          RecordSection(
            source: widget.source,
            title: 'Services',
            table: 'services',
            keyColumns: const ['service_id'],
            orderBy: const ['sort_order', 'name'],
            addLabel: 'Add a service',
            note: 'A service with records cannot be deleted. Untick Active to hide it instead.',
            itemName: (r) => '${r['name']}',
            columns: [
              RecordColumn('Code', (r) => '${r['service_id']}'),
              RecordColumn('Queue letter', (r) => '${r['queue_prefix']}'),
              RecordColumn('Service', (r) => '${r['name']}'),
              RecordColumn('Online booking', (r) => r['is_online_bookable'] == true ? 'Yes' : 'No'),
              RecordColumn('Urgent', (r) => yesNo(r['is_urgent'])),
              RecordColumn('Status', (r) => confirmationLabel(r['status'])),
              RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
            ],
            initialForAdd: () => {'is_online_bookable': true, 'is_active': true, 'status': 'to_confirm'},
            onChanged: loadLookups,
            fields: () => [
              FieldSpec(
                'service_id',
                'Service code',
                required: true,
                lockedWhenEditing: true,
                helper: 'Short and fixed, like SV01. It cannot change later.',
                pattern: RegExp(r'^[A-Za-z0-9_-]+$'),
                patternMessage: 'Letters, numbers, dash or underscore only',
              ),
              const FieldSpec('name', 'Name', required: true),
              FieldSpec(
                'queue_prefix',
                'Queue letter',
                required: true,
                helper: 'Starts the queue number, like A in A-014',
                pattern: RegExp(r'^[A-Z]{1,2}$'),
                patternMessage: 'One or two capital letters',
              ),
              const FieldSpec('description', 'Description', kind: FieldKind.multiline),
              const FieldSpec(
                'schedule_note',
                'Posted schedule (words)',
                helper: 'For example: Monday to Friday, 8 AM to 4 PM',
              ),
              const FieldSpec('min_age_years', 'Minimum age', kind: FieldKind.integer, min: 0, max: 130),
              const FieldSpec('max_age_years', 'Maximum age', kind: FieldKind.integer, min: 0, max: 130),
              const FieldSpec('sort_order', 'Order on screen', kind: FieldKind.integer, min: 0, max: 999, initial: 0),
              const FieldSpec('is_online_bookable', 'Patients can book this online', kind: FieldKind.flag),
              const FieldSpec('requires_diagnosis', 'Consultation needs a diagnosis category', kind: FieldKind.flag),
              const FieldSpec(
                'is_urgent',
                'Urgent service',
                kind: FieldKind.flag,
                helper: 'Still bookable, but the patient is told to come at once.',
              ),
              const FieldSpec(
                'urgent_message',
                'Urgent message',
                helper: 'Shown to the patient, like: Please come to the RHU at once.',
              ),
              const FieldSpec(
                'status',
                'RHU confirmation',
                kind: FieldKind.choice,
                choices: confirmationChoices,
                required: true,
              ),
              const FieldSpec('is_active', 'Active', kind: FieldKind.flag),
            ],
          ),
          RecordSection(
            source: widget.source,
            title: 'Route of each service',
            table: 'service_stations',
            keyColumns: const ['service_id', 'station_id'],
            orderBy: const ['service_id', 'step_order'],
            addLabel: 'Add a step',
            canDelete: true,
            note: 'Patients pass the stations in step order and keep one queue number. An optional step can be closed as Not needed.',
            emptyText: 'No steps yet. Add the stations a service passes through.',
            itemName: (r) =>
                'step ${r['step_order']} (${nameIn(lookups!['stations']!, 'station_id', r['station_id'])}) '
                'of ${nameIn(lookups!['services']!, 'service_id', r['service_id'])}',
            columns: [
              RecordColumn('Service', (r) => nameIn(lookups!['services']!, 'service_id', r['service_id'])),
              RecordColumn('Step', (r) => '${r['step_order']}'),
              RecordColumn('Station', (r) => nameIn(lookups!['stations']!, 'station_id', r['station_id'])),
              RecordColumn('Optional', (r) => yesNo(r['is_optional'])),
              RecordColumn('Usual minutes', (r) => r['expected_minutes'] == null ? '' : '${r['expected_minutes']}'),
            ],
            fields: () => [
              FieldSpec(
                'service_id',
                'Service',
                kind: FieldKind.choice,
                required: true,
                lockedWhenEditing: true,
                choices: choicesFrom('services', 'service_id'),
              ),
              FieldSpec(
                'station_id',
                'Station',
                kind: FieldKind.choice,
                required: true,
                lockedWhenEditing: true,
                choices: choicesFrom('stations', 'station_id'),
              ),
              const FieldSpec('step_order', 'Step number', kind: FieldKind.integer, required: true, min: 1, max: 99),
              const FieldSpec(
                'expected_minutes',
                'Usual minutes at this station',
                kind: FieldKind.decimal,
                min: 0.1,
                max: 999,
                helper: 'Optional. Real averages replace it later.',
              ),
              const FieldSpec('is_optional', 'Optional step', kind: FieldKind.flag),
            ],
          ),
        ],
      ],
    );
  }
}
