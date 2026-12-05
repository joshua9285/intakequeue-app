import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';

/// Stations (Fig. 16). Owner: Jane Arianne A. Gaela.
/// Where patients wait, in RHU order: 1 Vital Signs, 2 Assessment, 3 Consultation, 4 Pharmacy.
class StationsScreen extends StatelessWidget {
  const StationsScreen({super.key, required this.source});

  final AdminSource source;

  static const kinds = [
    ('vital_signs', 'Vital signs'),
    ('assessment', 'PhilHealth and health assessment'),
    ('consultation', 'Consultation'),
    ('pharmacy', 'Pharmacy'),
    ('other', 'Other'),
  ];

  @override
  Widget build(BuildContext context) => AdminPage(
    source: source,
    title: 'Stations',
    subtitle: 'The offices a patient waits at, in the order RHU Luisiana uses.',
    children: [
      RecordSection(
        source: source,
        title: 'Stations',
        table: 'stations',
        keyColumns: const ['station_id'],
        autoKey: nextCode('station_id', 'ST', width: 1),
        orderBy: const ['step_order'],
        addLabel: 'Add a station',
        note: 'Deactivate a station instead of deleting it, so past visits keep their history. Which services pass through a station is set on Services and routes.',
        initialForAdd: () => {'servers': 1, 'is_active': true, 'status': 'to_confirm'},
        itemName: (r) => '${r['name']}',
        tracksRhuConfirmation: true,
        columns: [
          RecordColumn('Order', (r) => '${r['step_order']}'),
          RecordColumn('Station', (r) => '${r['name']}'),
          RecordColumn(
            'Type',
            (r) => kinds.where((k) => k.$1 == r['station_kind']).firstOrNull?.$2 ?? '${r['station_kind']}',
          ),
          RecordColumn('Patients at a time', (r) => '${r['servers']}'),
          RecordColumn(
            'Usual minutes',
            (r) => r['expected_service_minutes'] == null ? 'Not set' : '${r['expected_service_minutes']}',
          ),
          RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
        ],
        fields: () => [
          FieldSpec(
            'station_id',
            'Station code',
            lockedWhenEditing: true,
            helper: codeHelper('ST5'),
            pattern: RegExp(r'^[A-Za-z0-9_-]+$'),
            patternMessage: 'Letters, numbers, dash or underscore only',
          ),
          const FieldSpec('name', 'Name', required: true),
          const FieldSpec('station_kind', 'Type', kind: FieldKind.choice, required: true, choices: kinds),
          const FieldSpec(
            'step_order',
            'Order',
            kind: FieldKind.integer,
            required: true,
            min: 1,
            max: 99,
            helper: 'Lower numbers come first: 1 is where a patient usually starts.',
          ),
          const FieldSpec(
            'servers',
            'Patients served at the same time',
            kind: FieldKind.integer,
            required: true,
            min: 1,
            max: 99,
            helper: 'Like 2 when two nurses take vital signs side by side.',
          ),
          const FieldSpec(
            'expected_service_minutes',
            'Usual minutes per patient',
            kind: FieldKind.decimal,
            min: 0.1,
            max: 999,
          ),
          const FieldSpec('schedule_note', 'Posted schedule (words)'),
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
    ],
  );
}
