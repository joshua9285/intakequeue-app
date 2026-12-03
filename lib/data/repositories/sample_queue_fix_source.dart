import 'dart:async';

import '../models/desk.dart' show IssuedNumber;
import '../models/queue_fix.dart';
import '../models/station_queue.dart';
import 'queue_fix_source.dart';

/// Made-up visits and disruptions for tests and previews ("Sample Patient N" only). Follows the
/// database's rules where the screens depend on them: a reason is required, a closed visit cannot
/// be closed again, an ended disruption cannot be ended twice.
class SampleQueueFixSource implements QueueFixSource {
  SampleQueueFixSource() {
    final t = DateTime.now();
    DateTime at(int h, int m) => DateTime(t.year, t.month, t.day, h, m);
    _visits.addAll([
      _visit(1, 'A-001', 'Sample Patient 1', 'General Medicine / Consultation', [
        _step(11, 'ST1', 1, 'completed', at(8, 2), at(8, 10), at(8, 18)),
        _step(12, 'ST2', 2, 'completed', at(8, 18), at(8, 25), at(8, 31)),
        _step(13, 'ST3', 3, 'waiting', at(8, 31)),
        _step(14, 'ST4', 4, 'pending'),
      ]),
      _visit(2, 'A-002', 'Sample Patient 2', 'General Medicine / Consultation', [
        _step(21, 'ST1', 1, 'skipped', at(8, 5), at(8, 20)),
        _step(22, 'ST2', 2, 'pending'),
        _step(23, 'ST3', 3, 'pending'),
        _step(24, 'ST4', 4, 'pending'),
      ]),
      _visit(3, 'F-001', 'Sample Patient 5', 'Dental', [
        _step(31, 'ST1', 1, 'completed', at(9, 0), at(9, 3), at(9, 9)),
        _step(32, 'ST2', 2, 'in_service', at(9, 9), at(9, 12)),
        _step(33, 'ST3', 3, 'pending'),
      ]),
    ]);
    _events.addAll([
      (visitId: 2, event: _event(at(8, 20), 'skip', 'called', 'skipped', null, 'Sample Nurse', 'Vital Signs')),
      (visitId: 2, event: _event(at(8, 12), 'call', 'waiting', 'called', null, 'Sample Nurse', 'Vital Signs')),
    ]);
    _disruptions.add(
      Disruption(
        id: 1,
        kind: 'staff_unavailable',
        stationId: 'ST4',
        stationName: 'Pharmacy',
        blocksCalls: true,
        startsAt: at(8, 30),
        expectedEndAt: at(9, 30),
        publicMessage: Disruption.messageFor('staff_unavailable'),
      ),
    );
  }

  static const _stations = {
    'ST1': 'Vital Signs',
    'ST2': 'PhilHealth and Assessment',
    'ST3': 'Consultation',
    'ST4': 'Pharmacy',
  };

  final _visits = <TodayVisit>[];
  final _events = <({int visitId, QueueEvent event})>[];
  final _disruptions = <Disruption>[];
  final _changes = StreamController<void>.broadcast();
  var _nextId = 100;

  /// How many times [recordEmergency] was called (the double-tap test).
  int emergencyCalls = 0;

  static TodayVisit _visit(int id, String label, String name, String service, List<VisitStep> steps) => TodayVisit(
    visitId: id,
    queueLabel: label,
    patientName: name,
    serviceName: service,
    status: 'active',
    steps: steps,
  );

  static VisitStep _step(int id, String station, int order, String status, [DateTime? q, DateTime? c, DateTime? d]) =>
      VisitStep(
        entryId: id,
        stationId: station,
        stationName: _stations[station]!,
        stepOrder: order,
        status: status,
        queuedAt: q,
        calledAt: c,
        completedAt: d,
      );

  static QueueEvent _event(
    DateTime at,
    String type,
    String? from,
    String to,
    String? reason,
    String who,
    String where,
  ) => QueueEvent(
    at: at,
    type: type,
    fromStatus: from,
    toStatus: to,
    reason: reason,
    actorName: who,
    stationName: where,
  );

  void _changed() => _changes.add(null);

  static void _needReason(String reason) {
    if (reason.trim().length < 3) throw const QueueActionException('A reason is required');
  }

  int _indexOfVisit(int visitId) {
    final i = _visits.indexWhere((v) => v.visitId == visitId);
    if (i < 0) throw const QueueActionException('Not allowed for this visit');
    return i;
  }

  TodayVisit _with(TodayVisit v, {String? status, List<VisitStep>? steps}) => TodayVisit(
    visitId: v.visitId,
    queueLabel: v.queueLabel,
    patientName: v.patientName,
    serviceName: v.serviceName,
    status: status ?? v.status,
    isEmergency: v.isEmergency,
    arrivedAt: v.arrivedAt,
    steps: steps ?? v.steps,
  );

  VisitStep _stepWith(VisitStep s, String status) => VisitStep(
    entryId: s.entryId,
    stationId: s.stationId,
    stationName: s.stationName,
    stepOrder: s.stepOrder,
    status: status,
    queuedAt: s.queuedAt,
    calledAt: status == 'waiting' ? null : s.calledAt,
    completedAt: status == 'completed' ? s.completedAt : null,
  );

  /// A visit by id (tests).
  TodayVisit visitById(int id) => _visits[_indexOfVisit(id)];

  @override
  bool get isSample => true;

  @override
  Stream<void> changes() => _changes.stream;

  @override
  Future<TodayVisit?> findVisit(String queueLabel, {DateTime? date}) async {
    final label = queueLabel.trim().toUpperCase();
    return _visits.where((v) => v.queueLabel == label).firstOrNull;
  }

  void _close(int visitId, String status, String reason) {
    _needReason(reason);
    final i = _indexOfVisit(visitId);
    final v = _visits[i];
    if (!v.isOpen || (status == 'completed' && !v.isEmergency)) {
      throw const QueueActionException('This visit cannot be closed that way');
    }
    _visits[i] = _with(
      v,
      status: status,
      steps: [
        for (final s in v.steps) const {'completed', 'transferred'}.contains(s.status) ? s : _stepWith(s, 'cancelled'),
      ],
    );
    _changed();
  }

  @override
  Future<void> markLeft(int visitId, String reason) async => _close(visitId, 'left', reason);

  @override
  Future<void> finishEmergency(int visitId, String reason) async => _close(visitId, 'completed', reason);

  @override
  Future<List<TodayVisit>> openEmergencies() async => [
    for (final v in _visits)
      if (v.isEmergency && v.isOpen) v,
  ];

  @override
  Future<IssuedNumber> recordEmergency({
    required int patientId,
    required String serviceId,
    String? stationId,
    int? expectedMinutes,
  }) async {
    emergencyCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final id = _nextId++;
    _visits.add(
      TodayVisit(
        visitId: id,
        patientName: 'Sample Patient $patientId',
        serviceName: serviceId,
        status: 'active',
        isEmergency: true,
        arrivedAt: DateTime.now(),
      ),
    );
    _changed();
    return IssuedNumber(visitId: id, isPriority: true);
  }

  @override
  Future<List<Disruption>> openDisruptions() async => [..._disruptions];

  @override
  Future<void> startDisruption({
    required String kind,
    required String message,
    String? stationId,
    required bool stopCalls,
    int? expectedMinutes,
  }) async {
    final now = DateTime.now();
    _disruptions.add(
      Disruption(
        id: _nextId++,
        kind: kind,
        stationId: stationId,
        stationName: _stations[stationId],
        blocksCalls: stopCalls,
        startsAt: now,
        expectedEndAt: expectedMinutes == null ? null : now.add(Duration(minutes: expectedMinutes)),
        publicMessage: message.trim(),
      ),
    );
    _changed();
  }

  int _indexOfDisruption(int id) {
    final i = _disruptions.indexWhere((d) => d.id == id);
    if (i < 0) throw const QueueActionException('This disruption is already over');
    return i;
  }

  @override
  Future<void> changeEstimate(int id, int minutes) async {
    final d = _disruptions[_indexOfDisruption(id)];
    _disruptions[_indexOfDisruption(id)] = Disruption(
      id: d.id,
      kind: d.kind,
      stationId: d.stationId,
      stationName: d.stationName,
      blocksCalls: d.blocksCalls,
      startsAt: d.startsAt,
      expectedEndAt: DateTime.now().add(Duration(minutes: minutes)),
      publicMessage: d.publicMessage,
    );
    _changed();
  }

  @override
  Future<void> endDisruption(int id) async {
    _disruptions.removeAt(_indexOfDisruption(id));
    _changed();
  }

  @override
  Future<List<QueueEvent>> history(int visitId) async => [
    for (final e in _events)
      if (e.visitId == visitId) e.event,
  ]..sort((a, b) => b.at.compareTo(a.at));

  ({int visit, int step}) _find(int entryId) {
    for (var i = 0; i < _visits.length; i++) {
      final j = _visits[i].steps.indexWhere((s) => s.entryId == entryId);
      if (j >= 0) return (visit: i, step: j);
    }
    throw const QueueActionException('Not allowed for this visit');
  }

  void _setStep(int entryId, String status, String type, String reason) {
    final at = _find(entryId);
    final v = _visits[at.visit];
    final s = v.steps[at.step];
    _visits[at.visit] = _with(v, steps: [...v.steps]..[at.step] = _stepWith(s, status));
    _events.add((
      visitId: v.visitId,
      event: _event(DateTime.now(), type, s.status, status, reason.trim(), 'Sample Desk', s.stationName),
    ));
    _changed();
  }

  @override
  Future<void> putBack(int entryId, String reason) async {
    _needReason(reason);
    final at = _find(entryId);
    if (!_visits[at.visit].steps[at.step].canPutBack) {
      throw const QueueActionException('Only a called or skipped patient can return to the line');
    }
    _setStep(entryId, 'waiting', 'requeue', reason);
  }

  @override
  Future<void> reopen(int entryId, String reason) async {
    _needReason(reason);
    final at = _find(entryId);
    final steps = _visits[at.visit].steps;
    if (!steps[at.step].canReopen) {
      throw const QueueActionException('Only a completed or transferred step can be reopened');
    }
    final later = steps.skip(at.step + 1).any((s) => const {'called', 'in_service', 'completed'}.contains(s.status));
    if (later) throw const QueueActionException('The next station already called this patient');
    _setStep(entryId, 'waiting', 'reopen', reason);
  }
}
