/// What the patient's "My queue" page shows (Fig. 5, roadmap J6).
/// Written by Jane for J6; Daniel reviews.
///
/// The page only ever holds the account holder's own visits and their family members' (RLS in the
/// database makes sure of it). Built from rows the database already gives a patient:
/// - `my_queue_status` view: where each visit is right now (waiting, called, in service)
/// - `my_queue_estimates()`: people ahead, booked time, estimated turn, delay message
/// - `visits`, `queue_entries`, `appointments`, `patients`, `stations`, `service_stations`
library;

/// Where a person is in their visit today.
enum QueueStage { booked, waiting, called, inService, skipped, completed }

/// One station of the visit's route, in order.
class RouteStop {
  const RouteStop({required this.name, required this.done});

  final String name;
  final bool done;
}

/// One person's ticket today.
class MyQueueCard {
  const MyQueueCard({
    required this.personName,
    required this.queueLabel,
    required this.serviceName,
    required this.stage,
    this.isPriority = false,
    this.stationName,
    this.stops = const [],
    this.stepNumber = 0,
    this.isPaused = false,
    this.peopleAhead,
    this.bookedFor,
    this.estimatedTurn,
    this.message,
    this.referenceNo,
  });

  /// First name only, so family members can be told apart on the account holder's phone.
  final String personName;
  final String queueLabel;
  final String serviceName;
  final QueueStage stage;
  final bool isPriority;

  /// The station to go to (or be at). Null once the visit is completed.
  final String? stationName;

  /// The visit's route, so the page can show "Station 2 of 4".
  final List<RouteStop> stops;

  /// 1-based position of [stationName] in [stops]; 0 when unknown.
  final int stepNumber;
  final bool isPaused;
  final int? peopleAhead;

  /// Booked time and estimated turn, in Philippine time. Null when unknown.
  final DateTime? bookedFor;
  final DateTime? estimatedTurn;

  /// Disruption or delay text from the RHU (`service_disruptions.public_message`, `appointments.delay_message`).
  final String? message;

  /// Appointment reference, shown while the patient is booked but not yet checked in.
  final String? referenceNo;

  bool get isDelayed => (message ?? '').isNotEmpty;

  /// Database `queue_status` word, so [QueueStatusColors.forStatus] and `Fmt.stepStatus` can name it.
  String get statusKey => switch (stage) {
    QueueStage.booked || QueueStage.waiting => 'waiting',
    QueueStage.called => 'called',
    QueueStage.inService => 'in_service',
    QueueStage.skipped => 'skipped',
    QueueStage.completed => 'completed',
  };
}

/// Everything the page shows at one moment.
class MyQueueSnapshot {
  const MyQueueSnapshot({this.cards = const []});

  /// Account holder first, then family members. Empty means no visit today.
  final List<MyQueueCard> cards;

  /// Philippine time (UTC+8): the database stores timestamps in UTC and the RHU runs on Asia/Manila.
  static DateTime? manila(Object? value) {
    final t = value == null ? null : DateTime.tryParse('$value');
    return t?.toUtc().add(const Duration(hours: 8));
  }

  /// Builds the cards from the rows listed at the top of this file.
  ///
  /// - [patients]: id, first_name, relationship_to_holder ('self' sorts first)
  /// - [status]: `my_queue_status` rows (one per visit today)
  /// - [estimates]: `my_queue_estimates()` rows
  /// - [visits]: id, is_priority, initial_service (name)
  /// - [steps]: queue_entries of those visits: visit_id, station_id, step_order, status
  /// - [appointments]: today's booked appointments: reference_no, patient_id, queue_label, service_id, service (name)
  /// - [stationNames]: station_id -> name
  /// - [serviceRoutes]: service_id -> station ids in order (for visits not checked in yet)
  factory MyQueueSnapshot.fromRows({
    required List<Map<String, dynamic>> patients,
    required List<Map<String, dynamic>> status,
    required List<Map<String, dynamic>> estimates,
    required List<Map<String, dynamic>> visits,
    required List<Map<String, dynamic>> steps,
    required List<Map<String, dynamic>> appointments,
    required Map<String, String> stationNames,
    required Map<String, List<String>> serviceRoutes,
  }) {
    final people = [...patients]
      ..sort((a, b) {
        int rank(Map<String, dynamic> p) => p['relationship_to_holder'] == 'self' ? 0 : 1;
        final byRank = rank(a).compareTo(rank(b));
        return byRank != 0 ? byRank : (a['id'] as num).compareTo(b['id'] as num);
      });
    final firstNames = {for (final p in people) p['id'] as num: ('${p['first_name'] ?? ''}').trim()};

    Map<String, dynamic>? estimateFor(Object? patientId, Object? label, String kind) => estimates
        .where((e) => e['patient_id'] == patientId && e['queue_label'] == label && e['status'] == kind)
        .firstOrNull;

    String stationName(Object? id) => stationNames['$id'] ?? '';

    final cards = <MyQueueCard>[];
    for (final person in people) {
      final id = person['id'] as num;
      final name = firstNames[id]!.isEmpty ? 'Patient' : firstNames[id]!;

      for (final row in status.where((r) => r['patient_id'] == id)) {
        final visit = visits.where((v) => v['id'] == row['visit_id']).firstOrNull;
        final mine = steps.where((s) => s['visit_id'] == row['visit_id']).toList()
          ..sort((a, b) => (a['step_order'] as num).compareTo(b['step_order'] as num));
        // Steps that were closed as not needed or moved elsewhere are not part of what the patient walks through.
        final route = [
          for (final s in mine)
            if (!const {'transferred', 'cancelled', 'not_needed'}.contains(s['status'])) s,
        ];
        final stops = [
          for (final s in route) RouteStop(name: stationName(s['station_id']), done: s['status'] == 'completed'),
        ];

        final visitStatus = row['visit_status'];
        final stepStatus = row['step_status'];
        final skipped = route.where((s) => s['status'] == 'skipped').firstOrNull;

        QueueStage? stage;
        if (visitStatus == 'completed') {
          stage = QueueStage.completed;
        } else if (visitStatus == 'active') {
          stage = switch (stepStatus) {
            'called' => QueueStage.called,
            'in_service' => QueueStage.inService,
            'waiting' => QueueStage.waiting,
            // No open step: the patient was skipped and is waiting to be put back.
            _ => skipped != null ? QueueStage.skipped : null,
          };
        }
        // Referred, left, incomplete or cancelled visits show no ticket.
        if (stage == null) continue;

        final current = stage == QueueStage.skipped ? skipped!['station_id'] : row['station_id'];
        final index = route.indexWhere((s) => s['station_id'] == current);
        final estimate = stage == QueueStage.waiting ? estimateFor(id, row['queue_label'], 'waiting') : null;
        cards.add(
          MyQueueCard(
            personName: name,
            queueLabel: '${row['queue_label'] ?? '—'}',
            serviceName: '${visit?['initial_service']?['name'] ?? ''}',
            stage: stage,
            isPriority: visit?['is_priority'] == true,
            stationName: stage == QueueStage.completed ? null : stationName(current),
            stops: stops,
            stepNumber: stage == QueueStage.completed ? stops.length : index + 1,
            isPaused: stage == QueueStage.waiting && row['is_paused'] == true,
            peopleAhead: stage == QueueStage.waiting
                ? (estimate?['people_ahead'] as num? ?? row['patients_ahead'] as num?)?.toInt()
                : null,
            bookedFor: manila(estimate?['booked_for']),
            estimatedTurn: manila(estimate?['estimated_turn']),
            message: estimate?['message'] as String?,
          ),
        );
      }

      // Booked for today but not checked in yet: no visit exists, so no queue number has been used.
      for (final a in appointments.where((a) => a['patient_id'] == id)) {
        final estimate = estimateFor(id, a['queue_label'], 'booked');
        final route = serviceRoutes['${a['service_id']}'] ?? const <String>[];
        final first = estimate?['station_id'] ?? (route.isEmpty ? null : route.first);
        cards.add(
          MyQueueCard(
            personName: name,
            queueLabel: '${a['queue_label'] ?? '—'}',
            serviceName: '${a['service']?['name'] ?? ''}',
            stage: QueueStage.booked,
            stationName: first == null ? null : stationName(first),
            stops: [for (final s in route) RouteStop(name: stationName(s), done: false)],
            stepNumber: 1,
            peopleAhead: (estimate?['people_ahead'] as num?)?.toInt(),
            bookedFor: manila(estimate?['booked_for']),
            estimatedTurn: manila(estimate?['estimated_turn']),
            message: estimate?['message'] as String?,
            referenceNo: a['reference_no'] as String?,
          ),
        );
      }
    }
    return MyQueueSnapshot(cards: cards);
  }
}
