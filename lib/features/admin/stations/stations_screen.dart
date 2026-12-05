import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';
import 'station_skips.dart';

/// Stations (Fig. 16). Owner: Jane Arianne A. Gaela.
/// Where patients wait, in RHU order: 1 Vital Signs, 2 Assessment, 3 Consultation, 4 Pharmacy.
/// A new visit's queue skips every station that is not active, so switching one off asks first, naming the
/// routes that would pass it by, and the table says which routes skip a station that is off.
class StationsScreen extends StatefulWidget {
  const StationsScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<StationsScreen> createState() => _StationsScreenState();
}

class _StationsScreenState extends State<StationsScreen> {
  /// The stations, services and route steps, for the Active column. Empty until read; the page works without them.
  List<DbRow> _stations = const [], _services = const [], _steps = const [];

  AdminSource get source => widget.source;

  static const kinds = [
    ('vital_signs', 'Vital signs'),
    ('assessment', 'PhilHealth and health assessment'),
    ('consultation', 'Consultation'),
    ('pharmacy', 'Pharmacy'),
    ('other', 'Other'),
  ];

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  Future<void> _loadRoutes() async {
    try {
      final stations = await source.rows('stations');
      final services = await source.rows('services');
      final steps = await source.rows('service_stations');
      if (mounted) {
        setState(() {
          _stations = stations;
          _services = services;
          _steps = steps;
        });
      }
    } catch (_) {}
  }

  /// "Yes", or for a station that is off, how many routes now pass it by.
  String _active(DbRow r) {
    if (r['is_active'] == true) return 'Yes';
    final skipping = routesWithout(r['station_id'], services: _services, steps: _steps, stations: _stations).length;
    return skipping == 0 ? 'No' : 'No: skipped in $skipping ${skipping == 1 ? 'route' : 'routes'}';
  }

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
        note:
            'To stop using a station, untick Active: past visits keep it, and new patients skip it on every route '
            'that has it. Routes are set on Services and routes.',
        warnBeforeSave: (values) => stationOffWarning(source, values),
        warningTitle: 'Patients will skip this station',
        // The Active column reads the stations again after each save.
        onChanged: _loadRoutes,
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
          RecordColumn('Active', _active),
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
            helper:
                'For every service at this station, unless its route step on Services and routes has usual minutes '
                'of its own: those win. Real averages replace both once 10 patients of a service are done here.',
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
