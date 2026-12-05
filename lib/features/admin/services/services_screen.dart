import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../schedules/booking_impact.dart';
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
    'service_stations': ['service_id', 'step_order'],
  };

  @override
  void initState() {
    super.initState();
    loadLookups();
  }

  String _stationName(DbRow r) => nameIn(lookups!['stations']!, 'station_id', r['station_id']);

  /// The steps of one service, in order.
  List<DbRow> _route(Object? serviceId) => [
    for (final r in lookups!['service_stations']!)
      if (r['service_id'] == serviceId) r,
  ]..sort((a, b) => (a['step_order'] as num).compareTo(b['step_order'] as num));

  /// One more than the last step, so a new station is added at the end.
  int _nextStep(Object? serviceId) {
    final route = _route(serviceId);
    return route.isEmpty ? 1 : (route.last['step_order'] as num).toInt() + 1;
  }

  bool _isEnd(DbRow step, {required bool first}) {
    final route = _route(step['service_id']);
    if (route.isEmpty) return true;
    return (first ? route.first : route.last)['station_id'] == step['station_id'];
  }

  /// A station appears once in a route, and each step number once.
  (String, String)? _checkStep(DbRow v, List<DbRow> others) {
    if (others.any((o) => o['station_id'] == v['station_id'])) {
      return ('station_id', 'This station is already a step of this route');
    }
    final taken = others.where((o) => '${o['step_order']}' == '${v['step_order']}').firstOrNull;
    return taken == null
        ? null
        : (
            'step_order',
            'Step ${v['step_order']} is already ${_stationName(taken)}. Use Move up or Move down instead.',
          );
  }

  /// True while a step is moving: every Move button waits, so two clicks cannot mix up the numbers.
  bool _moving = false;

  /// Why the last move did not work. It stays at the top until the next move, as on the patient site.
  String? _moveError;

  /// Swaps a step with the one above ([by] -1) or below (+1).
  Future<void> _move(DbRow step, int by, Future<void> Function() reload) async {
    final route = _route(step['service_id']);
    final i = route.indexWhere((r) => r['station_id'] == step['station_id']);
    if (i < 0 || i + by < 0 || i + by >= route.length) return;
    final a = route[i], b = route[i + by];
    final aStep = a['step_order'], bStep = b['step_order'];
    DbRow key(DbRow r) => {'service_id': r['service_id'], 'station_id': r['station_id']};
    Future<void> set(DbRow r, Object? n) => widget.source.update('service_stations', key(r), {'step_order': n});
    String? failed;
    setState(() {
      _moving = true;
      _moveError = null;
    });
    try {
      // A service cannot have two steps with one number, so one step waits on a free number (900+)
      // while the other takes its place. These are three saves.
      await set(a, 900 + (aStep as num).toInt());
      await set(b, aStep);
      await set(a, bStep);
    } catch (e) {
      // If one of the three failed, both steps go back to their old numbers, so a route never keeps a
      // step 9xx. Each put-back is tried on its own.
      for (final (r, n) in [(b, bStep), (a, aStep)]) {
        try {
          await set(r, n);
        } catch (_) {}
      }
      failed = 'Not moved. ${e is AdminException ? e.message : notSavedOffline}';
    }
    if (mounted) {
      if (failed == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Moved ${_stationName(a)}.')));
      } else {
        setState(() => _moveError = failed);
      }
    }
    await reload();
    await loadLookups();
    if (mounted) setState(() => _moving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      source: widget.source,
      title: 'Services and routes',
      subtitle: 'The programs patients can avail and the stations each one passes through. To be confirmed with RHU Luisiana.',
      children: [
        if (_moveError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_moveError!)),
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
            note:
                'A service with records cannot be deleted. Untick Active to hide it instead; its upcoming bookings '
                'are then marked Please reschedule.',
            warnBeforeSave: rescheduleWarningFor(widget.source, 'services'),
            itemName: (r) => '${r['name']}',
            tracksRhuConfirmation: true,
            check: ageRangeCheck,
            autoKey: nextCode('service_id', 'SV'),
            columns: [
              RecordColumn('Queue letter', (r) => '${r['queue_prefix']}'),
              RecordColumn('Service', (r) => '${r['name']}'),
              RecordColumn('Online booking', (r) => r['is_online_bookable'] == true ? 'Yes' : 'No'),
              RecordColumn('Urgent', (r) => yesNo(r['is_urgent'])),
              RecordColumn('Active', (r) => r['is_active'] == true ? 'Yes' : 'No'),
            ],
            initialForAdd: () => {'is_online_bookable': true, 'is_active': true, 'status': 'to_confirm'},
            onChanged: loadLookups,
            fields: () => [
              const FieldSpec.heading('Name and queue'),
              FieldSpec(
                'service_id',
                'Service code',
                lockedWhenEditing: true,
                helper: codeHelper('SV04'),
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
              const FieldSpec.heading('Booking'),
              const FieldSpec(
                'schedule_note',
                'Posted schedule (words)',
                helper: 'For example: Monday to Friday, 8 AM to 4 PM',
              ),
              const FieldSpec('min_age_years', 'Minimum age', kind: FieldKind.integer, min: 0, max: 130),
              const FieldSpec('max_age_years', 'Maximum age', kind: FieldKind.integer, min: 0, max: 130),
              const FieldSpec(
                'sort_order',
                'Order on screen',
                kind: FieldKind.integer,
                min: 0,
                max: 999,
                initial: 0,
                helper: 'Lower numbers come first in the patient\'s list of services.',
              ),
              const FieldSpec('is_online_bookable', 'Patients can book this online', kind: FieldKind.flag),
              const FieldSpec.heading('Consultation and urgency'),
              const FieldSpec(
                'requires_diagnosis',
                'Consultation needs a diagnosis category',
                kind: FieldKind.flag,
                helper:
                    'Set here for each service; there is no other switch. Leave it off for, e.g., immunization '
                    'of a healthy baby.',
              ),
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
              const FieldSpec.heading('Status'),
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
          // One route per service, in step order, so each reads as the path a patient walks.
          for (final (i, service) in lookups!['services']!.indexed)
            RecordSection(
              key: ValueKey('route-${service['service_id']}'),
              source: widget.source,
              title: 'Route of ${service['name']}',
              table: 'service_stations',
              keyColumns: const ['service_id', 'station_id'],
              orderBy: const ['step_order'],
              rowFilter: (r) => r['service_id'] == service['service_id'],
              fixedForAdd: {'service_id': service['service_id']},
              initialForAdd: () => {'step_order': _nextStep(service['service_id'])},
              addLabel: 'Add a step',
              canDelete: true,
              note: i == 0
                  ? 'Patients pass the stations in step order and keep one queue number. '
                        'An optional step can be closed as Not needed. Move up and Move down change the order.'
                  : null,
              emptyText: 'No steps yet. Add the stations this service passes through.',
              itemName: (r) => 'step ${r['step_order']} (${_stationName(r)}) of ${service['name']}',
              check: _checkStep,
              onChanged: loadLookups,
              extraActions: (r, reload) => [
                IconButton(
                  tooltip: 'Move ${_stationName(r)} up',
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: _moving || _isEnd(r, first: true) ? null : () => _move(r, -1, reload),
                ),
                IconButton(
                  tooltip: 'Move ${_stationName(r)} down',
                  icon: const Icon(Icons.arrow_downward),
                  onPressed: _moving || _isEnd(r, first: false) ? null : () => _move(r, 1, reload),
                ),
              ],
              columns: [
                RecordColumn('Step', (r) => '${r['step_order']}'),
                RecordColumn('Station', _stationName),
                RecordColumn('Optional', (r) => yesNo(r['is_optional'])),
                RecordColumn(
                  'Usual minutes',
                  (r) => r['expected_minutes'] == null ? 'Not set' : '${r['expected_minutes']}',
                ),
              ],
              fields: () => [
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
