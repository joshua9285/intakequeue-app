/// What the Exceptions and Corrections screens show: today's visits with their station steps,
/// disruptions (earthquake, typhoon, power outage ...) and the queue history (Fig. 11, 12).
library;

/// One station step of a visit (`queue_entries`).
class VisitStep {
  const VisitStep({
    required this.entryId,
    required this.stationId,
    required this.stationName,
    required this.stepOrder,
    required this.status,
    this.queuedAt,
    this.calledAt,
    this.completedAt,
  });

  factory VisitStep.fromRow(Map<String, dynamic> r) => VisitStep(
    entryId: (r['id'] as num).toInt(),
    stationId: r['station_id'] as String,
    stationName: ((r['station'] as Map?)?['name'] as String?) ?? r['station_id'] as String,
    stepOrder: (r['step_order'] as num?)?.toInt() ?? 0,
    status: r['status'] as String,
    queuedAt: _time(r['queued_at']),
    calledAt: _time(r['called_at']),
    completedAt: _time(r['completed_at']),
  );

  final int entryId;
  final String stationId;
  final String stationName;
  final int stepOrder;

  /// `pending`, `waiting`, `called`, `in_service`, `completed`, `skipped`, `transferred`, `cancelled` ...
  final String status;
  final DateTime? queuedAt;
  final DateTime? calledAt;
  final DateTime? completedAt;

  /// A called or skipped patient can return to the line (`requeue_patient`).
  bool get canPutBack => status == 'called' || status == 'skipped';

  /// A finished step can be opened again (`reopen_step`).
  bool get canReopen => status == 'completed' || status == 'transferred';
}

/// One visit of the day, found by its queue number (or listed as an open emergency).
class TodayVisit {
  const TodayVisit({
    required this.visitId,
    this.queueLabel,
    required this.patientName,
    required this.serviceName,
    required this.status,
    this.isEmergency = false,
    this.arrivedAt,
    this.steps = const [],
  });

  factory TodayVisit.fromRow(Map<String, dynamic> r) {
    final p = r['patient'] as Map?;
    final steps = [
      for (final e in (r['queue_entries'] as List? ?? const [])) VisitStep.fromRow(e as Map<String, dynamic>),
    ]..sort((a, b) => a.stepOrder.compareTo(b.stepOrder));
    return TodayVisit(
      visitId: (r['id'] as num).toInt(),
      queueLabel: r['queue_label'] as String?,
      patientName: [p?['first_name'], p?['last_name']].where((v) => v != null).join(' '),
      serviceName: ((r['service'] as Map?)?['name'] as String?) ?? '${r['initial_service_id'] ?? ''}',
      status: r['status'] as String,
      isEmergency: r['is_emergency'] == true,
      arrivedAt: _time(r['arrived_at']),
      steps: steps,
    );
  }

  /// The columns [TodayVisit.fromRow] reads, steps included.
  static const columns =
      'id, queue_label, status, is_emergency, arrived_at, initial_service_id, '
      'patient:patients(first_name, last_name), service:services!visits_initial_service_id_fkey(name), '
      'queue_entries(id, station_id, step_order, status, queued_at, called_at, completed_at, station:stations(name))';

  final int visitId;

  /// Null for an emergency, which is served at once without a number.
  final String? queueLabel;
  final String patientName;
  final String serviceName;

  /// `active`, `completed`, `referred`, `left`, `incomplete`, `cancelled`.
  final String status;
  final bool isEmergency;
  final DateTime? arrivedAt;
  final List<VisitStep> steps;

  bool get isOpen => status == 'active';

  String get shownStatus => switch (status) {
    'active' => 'In the queue',
    'completed' => 'Completed',
    'referred' => 'Referred',
    'left' => 'Left',
    'incomplete' => 'Incomplete',
    'cancelled' => 'Cancelled',
    _ => status,
  };
}

/// Something that stops or slows the queue (`service_disruptions`): an earthquake, a typhoon,
/// a power outage, a staff member called away. [stationId] null means the whole RHU.
class Disruption {
  const Disruption({
    required this.id,
    required this.kind,
    this.stationId,
    this.stationName,
    required this.blocksCalls,
    required this.startsAt,
    this.expectedEndAt,
    required this.publicMessage,
  });

  factory Disruption.fromRow(Map<String, dynamic> r) => Disruption(
    id: (r['id'] as num).toInt(),
    kind: r['kind'] as String,
    stationId: r['station_id'] as String?,
    stationName: (r['station'] as Map?)?['name'] as String?,
    blocksCalls: r['blocks_calls'] == true,
    startsAt: _time(r['starts_at']) ?? DateTime.now(),
    expectedEndAt: _time(r['expected_end_at']),
    publicMessage: r['public_message'] as String? ?? '',
  );

  static const columns =
      'id, kind, station_id, blocks_calls, starts_at, expected_end_at, public_message, station:stations(name)';

  /// What staff can start. `emergency` is made only by recording an emergency.
  static const kinds = {
    'earthquake': 'Earthquake',
    'typhoon_or_flood': 'Typhoon or flood',
    'fire': 'Fire',
    'power_outage': 'Power outage',
    'system_down': 'System down',
    'staff_unavailable': 'Staff unavailable',
    'other': 'Other',
  };

  /// The message for the public display, prefilled per kind; staff may change it.
  static String messageFor(String kind) => switch (kind) {
    'earthquake' => 'Service stopped due to an earthquake. Please follow the staff.',
    'typhoon_or_flood' => 'Service stopped due to typhoon. Please wait for staff.',
    'fire' => 'Service stopped due to a fire. Please follow the staff.',
    'power_outage' => 'Service is slower due to a power outage. Please wait for staff.',
    'system_down' => 'The queue system is down. Please wait for staff.',
    'staff_unavailable' => 'Staff are attending elsewhere. Please wait.',
    _ => 'Service is delayed. Please wait for staff.',
  };

  final int id;
  final String kind;
  final String? stationId;
  final String? stationName;
  final bool blocksCalls;
  final DateTime startsAt;
  final DateTime? expectedEndAt;
  final String publicMessage;

  String get kindLabel => kinds[kind] ?? (kind == 'emergency' ? 'Emergency' : kind);
  String get where => stationId == null ? 'Whole RHU' : (stationName ?? stationId!);
}

/// One line of a visit's history (`queue_events`): who changed which step, from what to what, and why.
class QueueEvent {
  const QueueEvent({
    required this.at,
    required this.type,
    this.fromStatus,
    required this.toStatus,
    this.reason,
    this.actorName,
    this.stationName,
  });

  final DateTime at;
  final String type;
  final String? fromStatus;
  final String toStatus;
  final String? reason;
  final String? actorName;
  final String? stationName;
}

DateTime? _time(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
