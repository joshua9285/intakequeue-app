import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../schedules/booking_impact.dart';
import '../stations/station_skips.dart';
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

  /// The route card, so Route on a service row can scroll to it.
  final _routeCard = GlobalKey();

  /// The service whose route is shown. One route at a time keeps the page short as services are added.
  Object? _shownRoute;

  /// Goes up after a route was copied, so the route cards read their steps again.
  int _routesVersion = 0;

  /// The service whose route is shown: the one picked, or the first.
  DbRow? _routeService() {
    final all = lookups!['services']!;
    return all.where((s) => s['service_id'] == _shownRoute).firstOrNull ?? all.firstOrNull;
  }

  /// Shows the route of [service] and scrolls to it, from the Route button on its row.
  void _showRoute(DbRow service) {
    setState(() {
      _shownRoute = service['service_id'];
      _moveError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _routeCard.currentContext;
      if (card != null) Scrollable.ensureVisible(card, duration: const Duration(milliseconds: 300), alignment: 0.05);
    });
  }

  /// Fills an empty route with the steps of another service, instead of adding them one form at a time.
  /// Steps already there are left out, so a retry after a failure does not add them twice.
  Future<void> _copyRoute(DbRow service) async {
    final from = [
      for (final s in lookups!['services']!)
        if (s['service_id'] != service['service_id'] && _route(s['service_id']).isNotEmpty) s,
    ];
    var copied = 0;
    final saved = await showRecordForm(
      context,
      title: 'Copy a route to ${service['name']}',
      saveLabel: 'Copy the steps',
      fields: [
        FieldSpec(
          'from',
          'Copy the steps of',
          kind: FieldKind.choice,
          required: true,
          choices: [
            for (final s in from)
              ('${s['service_id']}', '${s['name']} (${_route(s['service_id']).map(_stationName).join(', ')})'),
          ],
          helper: 'The same stations in the same order. Each step can be changed or deleted afterwards.',
        ),
      ],
      onSave: (v) async {
        final have = {
          for (final r in await widget.source.rows('service_stations', equals: {'service_id': service['service_id']}))
            '${r['station_id']}',
        };
        final steps = [
          for (final r in _route(v['from']))
            if (!have.contains('${r['station_id']}'))
              {
                'service_id': service['service_id'],
                'station_id': r['station_id'],
                'step_order': r['step_order'],
                'is_optional': r['is_optional'],
                'expected_minutes': r['expected_minutes'],
              },
        ];
        if (steps.isNotEmpty) await widget.source.insertAll('service_stations', steps);
        copied = steps.length;
      },
    );
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Copied $copied ${copied == 1 ? 'step' : 'steps'} to ${service['name']}.')));
    await loadLookups();
    if (mounted) setState(() => _routesVersion++);
  }

  String _stationName(DbRow r) => nameIn(lookups!['stations']!, 'station_id', r['station_id']);

  DbRow? _station(Object? id) => lookups!['stations']!.where((s) => s['station_id'] == id).firstOrNull;

  bool _stationOff(DbRow step) => _station(step['station_id'])?['is_active'] != true;

  /// The station of a step, and "not active: skipped" when new patients pass it by.
  String _stationCell(DbRow step) =>
      _stationOff(step) ? '${_stationName(step)} (not active: skipped)' : _stationName(step);

  /// A step's usual minutes: its own, or else the station's, which is then used.
  String _minutesCell(DbRow step) {
    if (step['expected_minutes'] != null) return '${step['expected_minutes']}';
    final own = _station(step['station_id'])?['expected_service_minutes'];
    return own == null ? 'Not set' : '$own (from Stations)';
  }

  /// Said above a route that passes a station that is off, so the table does not read as a normal route.
  String? _skipNotice(DbRow service) {
    final off = [
      for (final step in _route(service['service_id']))
        if (_stationOff(step)) _stationName(step),
    ];
    if (off.isEmpty) return null;
    final one = off.length == 1;
    final path = walkedPath(service['service_id'], steps: lookups!['service_stations']!, stations: lookups!['stations']!);
    return '${off.join(' and ')} ${one ? 'is' : 'are'} not active, so new patients of ${service['name']} skip '
        '${one ? 'it' : 'them'} and go: $path. Tick Active on Stations to bring ${one ? 'it' : 'them'} back.';
  }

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

  /// Each service has its own queue letter, or two services would hand out the same numbers.
  (String, String)? _letterTaken(DbRow v, List<DbRow> others) {
    final letter = '${v['queue_prefix'] ?? ''}'.trim();
    final user = others.where((o) => '${o['queue_prefix']}' == letter).firstOrNull;
    return letter.isEmpty || user == null
        ? null
        : ('queue_prefix', '$letter is already the letter of ${user['name']}. Choose another one.');
  }

  @override
  Widget build(BuildContext context) {
    return AdminPage(
      source: widget.source,
      title: 'Services and routes',
      subtitle: 'The programs patients can avail, and the stations each one passes through.',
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
            note: 'To stop a service, untick Active: past visits keep it. Route on a row shows its stations.',
            warnBeforeSave: rescheduleWarningFor(widget.source, 'services'),
            itemName: (r) => '${r['name']}',
            tracksRhuConfirmation: true,
            check: (v, others) => _letterTaken(v, others) ?? ageRangeCheck(v, others),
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
            extraActions: (r, _) => [
              Tooltip(
                message: 'Route of ${r['name']}',
                child: TextButton.icon(
                  onPressed: () => _showRoute(r),
                  icon: const Icon(Icons.alt_route, size: 20),
                  label: const Text('Route'),
                ),
              ),
            ],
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
          // One route at a time, in step order, so it reads as the path a patient walks.
          if (_routeService() case final service?)
            KeyedSubtree(
              key: _routeCard,
              child: RecordSection(
                key: ValueKey('route-${service['service_id']}-$_routesVersion'),
                // Align, or the card's stretched column would widen it to the full card.
                lead: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SizedBox(
                    width: 420,
                    child: AppDropdown<String>(
                      label: 'Show the route of',
                      value: '${service['service_id']}',
                      items: [for (final s in lookups!['services']!) ('${s['service_id']}', '${s['name']}')],
                      helper: 'Or use Route on a service row above.',
                      onChanged: (v) => setState(() {
                        _shownRoute = v;
                        _moveError = null;
                      }),
                    ),
                  ),
                ),
                notice: _moveError ?? _skipNotice(service),
                sortable: false,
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
                note:
                    'Patients pass these stations in step order, with one queue number. Move up and Move down change '
                    'the order.',
                emptyText: 'No steps yet. Add the stations this service passes through.',
                emptyAction:
                    _route(service['service_id']).isEmpty &&
                        lookups!['services']!.any(
                          (s) => s['service_id'] != service['service_id'] && _route(s['service_id']).isNotEmpty,
                        )
                    ? OutlinedButton.icon(
                        onPressed: () => _copyRoute(service),
                        icon: const Icon(Icons.content_copy),
                        label: const Text('Copy the steps of another service'),
                      )
                    : null,
                itemName: (r) => 'step ${r['step_order']} (${_stationName(r)}) of ${service['name']}',
                check: _checkStep,
                onChanged: loadLookups,
                // A switched-off arrow says why, so it does not look broken.
                extraActions: (r, reload) => [
                  IconButton(
                    tooltip: _isEnd(r, first: true)
                        ? '${_stationName(r)} is already the first step'
                        : 'Move ${_stationName(r)} up',
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: _moving || _isEnd(r, first: true) ? null : () => _move(r, -1, reload),
                  ),
                  IconButton(
                    tooltip: _isEnd(r, first: false)
                        ? '${_stationName(r)} is already the last step'
                        : 'Move ${_stationName(r)} down',
                    icon: const Icon(Icons.arrow_downward),
                    onPressed: _moving || _isEnd(r, first: false) ? null : () => _move(r, 1, reload),
                  ),
                ],
                columns: [
                  RecordColumn('Step', (r) => '${r['step_order']}'),
                  RecordColumn('Station', _stationCell),
                  RecordColumn('Optional', (r) => yesNo(r['is_optional'])),
                  RecordColumn('Usual minutes', _minutesCell),
                ],
                fields: () => [
                  FieldSpec(
                    'station_id',
                    'Station',
                    kind: FieldKind.choice,
                    required: true,
                    lockedWhenEditing: true,
                    lockedNote: 'To use another station here, delete this step and add a new one.',
                    choices: [
                      for (final st in lookups!['stations']!)
                        (
                          '${st['station_id']}',
                          st['is_active'] == true ? '${st['name']}' : '${st['name']} (not active: skipped)',
                        ),
                    ],
                  ),
                  const FieldSpec(
                    'step_order',
                    'Step number',
                    kind: FieldKind.integer,
                    required: true,
                    min: 1,
                    max: 99,
                  ),
                  const FieldSpec(
                    'expected_minutes',
                    'Usual minutes at this station',
                    kind: FieldKind.decimal,
                    min: 0.1,
                    max: 999,
                    helper:
                        'Optional. For this service, used instead of the usual minutes on Stations. Real averages '
                        'replace both once 10 patients are done here.',
                  ),
                  const FieldSpec('is_optional', 'Optional step', kind: FieldKind.flag),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
