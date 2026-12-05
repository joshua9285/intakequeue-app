import 'dart:async';

import '../models/station_queue.dart';
import 'station_queue_source.dart';

/// Made-up queue for building and showing the screen before staff accounts and data exist.
/// It follows the same rules as the database: priority lane first, then place in line; a recall
/// limit; a patient moves to the next station of their service's route when a step is completed.
/// No real people: every patient is "Sample Patient N".
class SampleStationQueueSource implements StationQueueSource {
  SampleStationQueueSource() {
    _seed();
  }

  static const recallLimit = 3;

  static const _stations = [
    (id: 'ST1', name: 'Vital Signs'),
    (id: 'ST2', name: 'PhilHealth and Assessment'),
    (id: 'ST3', name: 'Consultation'),
    (id: 'ST4', name: 'Pharmacy'),
  ];

  /// Letter, name, route (station ids in order). A small sample of the RHU's services.
  static const _services = [
    (letter: 'A', name: 'General Medicine / Consultation', route: ['ST1', 'ST2', 'ST3', 'ST4']),
    (letter: 'B', name: 'NCD / Maintenance Meds', route: ['ST1', 'ST2', 'ST3', 'ST4']),
    (letter: 'C', name: 'Immunization of Babies', route: ['ST1', 'ST2', 'ST3']),
    (letter: 'E', name: 'Prenatal and Postnatal Check-up', route: ['ST1', 'ST2', 'ST3', 'ST4']),
    (letter: 'F', name: 'Dental', route: ['ST1', 'ST2', 'ST3', 'ST4']),
    (letter: 'K', name: 'Laboratory', route: ['ST2', 'ST3']),
    (letter: 'P', name: 'Family Planning', route: ['ST1', 'ST2', 'ST3', 'ST4']),
    (letter: 'T', name: 'Pharmacy', route: ['ST4']),
  ];

  final _entries = <_Row>[];

  /// Visits whose last step was completed: gone from every queue, but a step can still be reopened.
  final _ended = <_Row>[];
  final _changes = StreamController<void>.broadcast();

  /// Open pauses: station id -> reason and start time.
  final _paused = <String, ({String reason, DateTime at})>{};
  var _nextId = 1;
  var _clock = 0;

  @override
  bool get isSample => true;

  void _seed() {
    // (service letter, number, station index, priority, status)
    const rows = [
      ('A', 14, 0, false, 'in_service'),
      ('A', 15, 0, true, 'waiting'),
      ('E', 3, 0, false, 'waiting'),
      ('A', 16, 0, false, 'waiting'),
      ('C', 2, 0, false, 'waiting'),
      ('F', 4, 0, false, 'waiting'),
      ('B', 7, 1, false, 'called'),
      ('P', 2, 1, false, 'waiting'),
      ('K', 5, 1, true, 'waiting'),
      ('A', 12, 1, false, 'waiting'),
      ('A', 9, 2, false, 'in_service'),
      ('E', 2, 2, true, 'waiting'),
      ('A', 10, 2, false, 'waiting'),
      ('B', 5, 2, false, 'waiting'),
      ('F', 3, 2, false, 'skipped'),
      ('A', 6, 3, false, 'called'),
      ('T', 1, 3, false, 'waiting'),
      ('B', 4, 3, false, 'waiting'),
    ];
    for (final r in rows) {
      _add(r.$1, r.$2, _stations[r.$3].id, priority: r.$4, status: r.$5);
    }
  }

  _Row _add(String letter, int number, String stationId, {bool priority = false, String status = 'waiting'}) {
    final svc = _services.firstWhere((s) => s.letter == letter);
    final row = _Row(
      id: _nextId++,
      visitId: 1000 + _nextId,
      letter: letter,
      number: number,
      serviceName: svc.name,
      route: svc.route,
      stationId: stationId,
      priority: priority,
      status: status,
      line: _clock++,
      patient: 'Sample Patient $number',
    );
    _entries.add(row);
    return row;
  }

  List<_Row> _at(String stationId) => _entries.where((r) => r.stationId == stationId).toList();

  QueueEntry _entry(_Row r) => QueueEntry(
    entryId: r.id,
    visitId: r.visitId,
    queueLabel: r.label,
    status: r.status,
    serviceLetter: r.letter,
    serviceName: r.serviceName,
    isPriority: r.priority,
    patientName: r.patient,
    ageSex: null,
    waitingSince: DateTime.now().subtract(Duration(minutes: 4 + (r.line % 9) * 3)),
    recallCount: r.recalls,
  );

  QueueStation _station(({String id, String name}) s, int index) {
    final rows = _at(s.id);
    final active = rows.where((r) => r.status == 'called' || r.status == 'in_service').firstOrNull;
    return QueueStation(
      stationId: s.id,
      name: s.name,
      stepOrder: index + 1,
      isPaused: _paused.containsKey(s.id),
      pauseReason: _paused[s.id]?.reason,
      pausedAt: _paused[s.id]?.at,
      waitingCount: rows.where((r) => r.status == 'waiting').length,
      nowServing: active?.label,
    );
  }

  @override
  Future<List<QueueStation>> stations() async => [for (final (i, s) in _stations.indexed) _station(s, i)];

  @override
  Future<Set<String>?> myStationIds() async => null;

  @override
  Future<StationQueue> queue(String stationId) async {
    final index = _stations.indexWhere((s) => s.id == stationId);
    if (index < 0) throw const QueueActionException('This station does not exist.');
    final rows = _at(stationId);
    // Same order as call_next_patient: priority lane first, then place in line.
    int rank(_Row r) => r.status != 'waiting' ? 2 : (r.priority ? 0 : 1);
    rows.sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : a.line.compareTo(b.line));
    return StationQueue(
      station: _station(_stations[index], index),
      entries: [for (final r in rows) _entry(r)],
      services: [
        for (final s in _services)
          if (s.route.contains(stationId)) StationService(serviceId: s.letter, letter: s.letter, name: s.name),
      ],
      recallLimit: recallLimit,
    );
  }

  @override
  Stream<void> changes() => _changes.stream;

  _Row _row(int id) => _entries.firstWhere(
    (r) => r.id == id,
    orElse: () => throw const QueueActionException('That number is no longer in the queue.'),
  );

  void _done() => _changes.add(null);

  @override
  Future<bool> callNext(String stationId) async {
    if (_paused.containsKey(stationId)) throw const QueueActionException('This station is paused.');
    final waiting = _at(stationId).where((r) => r.status == 'waiting').toList()
      ..sort((a, b) {
        if (a.priority != b.priority) return a.priority ? -1 : 1;
        return a.line.compareTo(b.line);
      });
    if (waiting.isEmpty) return false;
    waiting.first.status = 'called';
    _done();
    return true;
  }

  @override
  Future<void> recall(int entryId) async {
    final r = _row(entryId);
    if (r.recalls >= recallLimit) throw const QueueActionException('Recall limit reached; mark as skipped.');
    r.recalls++;
    _done();
  }

  @override
  Future<void> skip(int entryId) async {
    _row(entryId).status = 'skipped';
    _done();
  }

  @override
  Future<void> startService(int entryId) async {
    _row(entryId).status = 'in_service';
    _done();
  }

  @override
  Future<void> completeStep(int entryId) async {
    final r = _row(entryId);
    // Kept so the step can be reopened (undo), like the step row the database keeps.
    r.finished = (stationId: r.stationId, line: r.line);
    final next = r.route.indexOf(r.stationId) + 1;
    if (next < r.route.length) {
      // Same queue number, next station of the route.
      r
        ..stationId = r.route[next]
        ..status = 'waiting'
        ..recalls = 0
        ..line = _clock++;
    } else {
      _entries.remove(r);
      _ended.add(r);
    }
    _done();
  }

  @override
  Future<void> reopen(int entryId, {required String reason}) async {
    final r = _entries.where((r) => r.id == entryId).firstOrNull ?? _ended.where((r) => r.id == entryId).firstOrNull;
    final back = r?.finished;
    if (r == null || back == null) {
      throw const QueueActionException('Only a completed or transferred step can be reopened.');
    }
    if (!_ended.contains(r) && (r.status == 'called' || r.status == 'in_service')) {
      throw const QueueActionException('The next station already called this patient.');
    }
    if (_ended.remove(r)) {
      _entries.add(r);
    }
    r
      ..stationId = back.stationId
      ..line = back.line
      ..status = 'waiting'
      ..recalls = 0
      ..finished = null;
    _done();
  }

  @override
  Future<void> putBack(int entryId, {required String reason}) async {
    _row(entryId)
      ..status = 'waiting'
      ..recalls = 0;
    _done();
  }

  @override
  Future<void> transfer(int entryId, String toStationId, {required String reason}) async {
    final r = _row(entryId);
    // Kept so the transfer can be undone (reopen_step also reopens a transferred step).
    r.finished = (stationId: r.stationId, line: r.line);
    r
      ..stationId = toStationId
      ..status = 'waiting'
      ..recalls = 0
      ..line = _clock++;
    _done();
  }

  @override
  Future<int> pause(String stationId, {required String reason, String? moveTo}) async {
    if (_paused.containsKey(stationId)) throw const QueueActionException('This station is already paused.');
    _paused[stationId] = (reason: reason, at: DateTime.now());
    var moved = 0;
    if (moveTo != null) {
      // Like move_waiting_patients: order kept, same numbers.
      for (final r in _at(stationId).where((r) => r.status == 'waiting')) {
        r.stationId = moveTo;
        moved++;
      }
    }
    _done();
    return moved;
  }

  @override
  Future<void> resume(String stationId) async {
    _paused.remove(stationId);
    _done();
  }
}

class _Row {
  _Row({
    required this.id,
    required this.visitId,
    required this.letter,
    required this.number,
    required this.serviceName,
    required this.route,
    required this.stationId,
    required this.priority,
    required this.status,
    required this.line,
    required this.patient,
  });

  final int id;
  final int visitId;
  final String letter;
  final int number;
  final String serviceName;
  final List<String> route;
  final bool priority;
  final String patient;
  String stationId;
  String status;
  int line;
  int recalls = 0;

  /// The step completed last (station and place in line), until the next one is.
  ({String stationId, int line})? finished;

  String get label => '$letter-${number.toString().padLeft(3, '0')}';
}
