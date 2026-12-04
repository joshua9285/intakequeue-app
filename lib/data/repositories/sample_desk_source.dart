import 'dart:async';

import '../models/desk.dart';
import '../models/patient_portal.dart';
import '../models/queue_fix.dart';
import '../models/station_queue.dart';
import 'desk_source.dart';
import 'patient_repository.dart' show Barangay;

/// Made-up front desk data for tests and previews. No real people: every patient is
/// "Sample Patient N". It follows the database's rules where the screens depend on them.
class SampleDeskSource extends DeskSource {
  SampleDeskSource() {
    final year = DateTime.now().year;
    _add(1, DateTime(1959, 3, 14), 'M', 'B01'); // senior
    _add(2, DateTime(1988, 7, 2), 'F', 'B02', philhealth: 'member'); // card ticked online, not yet checked
    _add(3, DateTime(1995, 11, 20), 'F', 'B03', pwd: true); // PWD card not yet checked
    _add(4, DateTime(year - 8, 5, 5), 'M', 'B01', guardian: 'Sample Guardian 4'); // minor
    _add(5, DateTime(1979, 1, 30), 'F', 'B02');
    _add(6, DateTime(2001, 9, 9), 'M', 'OUT');
    // Today's bookings: (reference, slot, patient, service, status, needs reschedule)
    _booking(101, '08:00', 1, 'S01', 'booked');
    _booking(102, '08:00', 2, 'S05', 'booked');
    _booking(103, '09:00', 5, 'S06', 'checked_in');
    _booking(104, '09:00', 3, 'S01', 'booked', reschedule: 'Delayed past closing time');
    _booking(105, '10:00', 6, 'S01', 'no_show');
    // Yesterday's outage, already typed in.
    final y = rhuToday().subtract(const Duration(days: 1));
    _outages.add(
      Outage(
        id: 1,
        startedAt: DateTime(y.year, y.month, y.day, 9),
        endedAt: DateTime(y.year, y.month, y.day, 10, 30),
        reason: 'Internet down',
      ),
    );
    _encoded.add((
      outageId: 1,
      line: EncodedVisit(
        visitId: 900,
        paperNo: 'P-001',
        patientName: 'Sample Patient 4',
        serviceName: 'Dental',
        arrivedAt: DateTime(y.year, y.month, y.day, 9, 5),
        completedAt: DateTime(y.year, y.month, y.day, 9, 40),
        status: 'completed',
      ),
    ));
  }

  /// Makes the next [recordConsent] fail like a lost connection (tests).
  bool failNextConsent = false;

  /// How many times [checkIn] was called (the double-tap test).
  int checkInCalls = 0;

  /// How many times [walkIn] was called (the double-tap test).
  int walkInCalls = 0;

  /// Makes [walkIn] refuse like a full day (tests).
  bool walkInsFull = false;

  static const _barangays = <Barangay>[
    (code: 'B01', name: 'Zone 1', isOutside: false),
    (code: 'B02', name: 'Zone 2', isOutside: false),
    (code: 'B03', name: 'San Jose', isOutside: false),
    (code: 'OUT', name: 'Outside Luisiana', isOutside: true),
  ];

  static const _services = [
    (id: 'S01', letter: 'A', name: 'General Medicine / Consultation', first: 'Vital Signs', today: true),
    (id: 'S05', letter: 'E', name: 'Prenatal and Postnatal Check-up', first: 'Vital Signs', today: true),
    (id: 'S06', letter: 'F', name: 'Dental', first: 'Vital Signs', today: true),
    // Not scheduled today: bookable for another day, not as a walk-in.
    (id: 'S08', letter: 'H', name: 'Family Planning', first: 'Vital Signs', today: false),
  ];

  final _patients = <DeskPatient>[];
  final _bookings = <DeskBooking>[];

  /// Bookings on other days: not listed at the desk, but found by reference number.
  final _otherDays = <DeskBooking>[];
  final _visits = <SampleVisit>[];
  final _changes = StreamController<void>.broadcast();
  var _nextRef = 200;
  final _consented = <int>{};
  final _outages = <Outage>[];
  final _encoded = <({int outageId, EncodedVisit line})>[];
  var _nextId = 1;

  void _add(
    int n,
    DateTime birthdate,
    String sex,
    String barangay, {
    String? philhealth,
    bool pwd = false,
    String? guardian,
  }) {
    final id = _nextId++;
    _patients.add(
      DeskPatient(
        id: id,
        patientNo: 'P-${id.toString().padLeft(6, '0')}',
        firstName: 'Sample',
        lastName: 'Patient $n',
        birthdate: birthdate,
        sex: sex,
        barangay: _barangays.firstWhere((b) => b.code == barangay).name,
        contactNumber: '0917000000$n',
        guardianName: guardian,
        philhealthMembership: philhealth,
        isPwd: pwd,
      ),
    );
    _consented.add(id);
  }

  void _booking(int ref, String startsAt, int patient, String serviceId, String status, {String? reschedule}) {
    final p = _patients[patient - 1];
    final svc = _services.firstWhere((s) => s.id == serviceId);
    String? label;
    if (status == 'checked_in') {
      label = _nextLabel(svc.letter);
      _visits.add(
        SampleVisit(id: _visits.length + 1, patientId: p.id, serviceId: serviceId, label: label, appointmentId: ref),
      );
    }
    _bookings.add(
      DeskBooking(
        appointmentId: ref,
        referenceNo: 'IQ-${ref.toString().padLeft(6, '0')}',
        patientId: p.id,
        patientName: p.fullName,
        patientNo: p.patientNo,
        birthdate: p.birthdate,
        serviceId: serviceId,
        serviceName: svc.name,
        startsAt: startsAt,
        date: rhuToday(),
        status: status,
        needsReschedule: reschedule != null,
        rescheduleReason: reschedule,
        queueLabel: label,
      ),
    );
  }

  /// The next number of a service letter today: A-001, A-002 ...
  String _nextLabel(String letter) {
    final n = _visits.where((v) => v.label?.startsWith('$letter-') ?? false).length + 1;
    return '$letter-${n.toString().padLeft(3, '0')}';
  }

  void _changed() => _changes.add(null);

  bool hasConsent(int patientId) => _consented.contains(patientId);

  DeskPatient patientById(int id) => _patients.firstWhere(
    (p) => p.id == id,
    orElse: () => throw const QueueActionException('Patient record not found or archived'),
  );

  @override
  bool get isSample => true;

  @override
  Future<List<DeskPatient>> findPatients(String name, {DateTime? birthdate}) async {
    final words = name.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return _patients
        .where((p) {
          final hay = '${p.firstName} ${p.lastName} ${p.patientNo}'.toLowerCase();
          return words.every(hay.contains) && (birthdate == null || p.birthdate == birthdate);
        })
        .take(20)
        .toList();
  }

  @override
  Future<DeskPatient> addPatient(NewPatient patient, {String channel = 'front_desk'}) async {
    final id = _nextId++;
    final saved = DeskPatient(
      id: id,
      patientNo: 'P-${id.toString().padLeft(6, '0')}',
      firstName: patient.firstName.trim(),
      lastName: patient.lastName.trim(),
      middleName: patient.middleName,
      birthdate: patient.birthdate,
      sex: patient.sex,
      barangay: _barangays.where((b) => b.code == patient.barangayCode).firstOrNull?.name,
      contactNumber: patient.noPhone ? null : patient.contactNumber,
      guardianName: patient.guardianName,
      philhealthMembership: patient.cards.philhealthMembership,
      philhealthNo: patient.cards.philhealthNo,
      isPwd: patient.cards.isPwd,
      pwdIdNo: patient.cards.pwdIdNo,
      disabilityType: patient.cards.disabilityType,
    );
    _patients.add(saved);
    return saved;
  }

  @override
  Future<void> recordConsent(
    int patientId, {
    required String grantedBy,
    required bool isGuardian,
    String channel = 'front_desk',
  }) async {
    if (failNextConsent) {
      failNextConsent = false;
      throw const QueueActionException(QueueActionException.offline);
    }
    _consented.add(patientId);
  }

  @override
  Future<void> saveCards(int patientId, CardDetails cards) async {
    final i = _patients.indexWhere((p) => p.id == patientId);
    final p = _patients[i];
    _patients[i] = DeskPatient(
      id: p.id,
      patientNo: p.patientNo,
      firstName: p.firstName,
      lastName: p.lastName,
      middleName: p.middleName,
      birthdate: p.birthdate,
      sex: p.sex,
      barangay: p.barangay,
      contactNumber: p.contactNumber,
      guardianName: p.guardianName,
      philhealthMembership: cards.philhealthMembership,
      philhealthNo: cards.hasPhilhealth ? cards.philhealthNo : null,
      isPwd: cards.isPwd,
      pwdIdNo: cards.isPwd ? cards.pwdIdNo : null,
      disabilityType: cards.isPwd ? cards.disabilityType : null,
    );
  }

  @override
  Future<List<PriorityGroup>> priorityGroups() async => const [
    PriorityGroup(code: 'senior', label: 'Senior citizen', minAge: 60),
    PriorityGroup(code: 'pwd', label: 'PWD'),
    PriorityGroup(code: 'pregnant', label: 'Pregnant'),
  ];

  @override
  Future<List<Barangay>> barangays() async => _barangays;
  @override
  Stream<void> changes() => _changes.stream;

  @override
  Future<List<DeskBooking>> todaysBookings() async => [..._bookings]..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  @override
  Future<DeskCounts> todaysCounts() async => DeskCounts(
    checkedIn: _visits.length,
    waiting: _visits.where((v) => v.status == 'active').length,
    completed: _visits.where((v) => v.status == 'completed').length,
  );

  @override
  Future<BookingCatalog> catalog() async => BookingCatalog(
    services: [for (final s in _services) BookableService(id: s.id, name: s.name)],
    purposes: const [
      VisitPurpose(code: 'checkup', label: 'Check-up or illness', serviceId: 'S01'),
      VisitPurpose(code: 'prenatal', label: 'Prenatal check-up', serviceId: 'S05'),
      VisitPurpose(code: 'dental', label: 'Tooth problem', serviceId: 'S06'),
    ],
  );

  @override
  Future<List<SlotOption>> slots(String serviceId, DateTime date) async => const [
    SlotOption(slotId: 1, startsAt: '08:00', endsAt: '09:00', slotsLeft: 5),
    SlotOption(slotId: 2, startsAt: '09:00', endsAt: '10:00', slotsLeft: 3),
    SlotOption(slotId: 3, startsAt: '10:00', endsAt: '11:00', slotsLeft: 0),
  ];

  @override
  Future<DeskBooking> book({
    required int patientId,
    required String serviceId,
    required String purposeCode,
    required int slotId,
    required DateTime date,
  }) async {
    final p = patientById(patientId);
    final svc = _services.firstWhere((s) => s.id == serviceId);
    final slot = (await slots(serviceId, date)).firstWhere((s) => s.slotId == slotId);
    final ref = _nextRef++;
    final booking = DeskBooking(
      appointmentId: ref,
      referenceNo: 'IQ-${ref.toString().padLeft(6, '0')}',
      patientId: p.id,
      patientName: p.fullName,
      patientNo: p.patientNo,
      birthdate: p.birthdate,
      serviceId: serviceId,
      serviceName: svc.name,
      startsAt: slot.startsAt,
      date: date,
      status: 'booked',
    );
    // Only today's bookings are listed at the desk.
    final now = rhuToday();
    final today = date.year == now.year && date.month == now.month && date.day == now.day;
    (today ? _bookings : _otherDays).add(booking);
    _changed();
    return booking;
  }

  @override
  Future<DeskBooking?> findBooking(String referenceNo) async {
    final ref = DeskSource.normaliseReference(referenceNo);
    return [..._bookings, ..._otherDays].where((b) => b.referenceNo == ref).firstOrNull;
  }

  @override
  Future<DeskPatient> patient(int id) async => patientById(id);

  @override
  Future<IssuedNumber> checkIn(int appointmentId, {String? priority}) async {
    checkInCalls++;
    // A short wait like the network's, so a second tap can arrive before the answer.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final i = _bookings.indexWhere((b) => b.appointmentId == appointmentId);
    if (i < 0 || _bookings[i].status != 'booked') {
      throw const QueueActionException('This booking is not for today or is no longer booked; serve as walk-in');
    }
    final b = _bookings[i];
    final svc = _services.firstWhere((s) => s.id == b.serviceId);
    final label = _nextLabel(svc.letter);
    final visit = SampleVisit(
      id: _visits.length + 1,
      patientId: b.patientId,
      serviceId: b.serviceId,
      label: label,
      appointmentId: appointmentId,
      priority: priority,
    );
    _visits.add(visit);
    _bookings[i] = b.copyWith(status: 'checked_in', queueLabel: label);
    _changed();
    return IssuedNumber(visitId: visit.id, queueLabel: label, firstStation: svc.first, isPriority: priority != null);
  }

  @override
  Future<List<DeskService>> servicesToday() async => _byName([
    for (final s in _services)
      if (s.today) DeskService(serviceId: s.id, name: s.name, letter: s.letter),
  ]);

  /// The desk lists services by name, like the database query does.
  static List<DeskService> _byName(List<DeskService> list) => list..sort((a, b) => a.name.compareTo(b.name));

  @override
  Future<IssuedNumber> walkIn(
    int patientId,
    String serviceId, {
    String? priority,
    String? visitType,
    String? reason,
  }) async {
    walkInCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    patientById(patientId);
    if (!_consented.contains(patientId)) throw const QueueActionException('Record the data privacy consent first');
    final svc = _services.where((s) => s.id == serviceId && s.today).firstOrNull;
    if (svc == null) throw const QueueActionException('This service is not offered today');
    if (walkInsFull) throw const QueueActionException('The walk-in limit for today is reached');
    final label = _nextLabel(svc.letter);
    final visit = SampleVisit(
      id: _visits.length + 1,
      patientId: patientId,
      serviceId: serviceId,
      label: label,
      priority: priority,
    );
    _visits.add(visit);
    _changed();
    return IssuedNumber(visitId: visit.id, queueLabel: label, firstStation: svc.first, isPriority: priority != null);
  }

  @override
  Future<List<DeskService>> services() async =>
      _byName([for (final s in _services) DeskService(serviceId: s.id, name: s.name, letter: s.letter)]);

  /// Puts the visit with this number in service (tests: closing the day must wait).
  void serveNow(String label) => _visits.firstWhere((v) => v.label == label).inService = true;

  /// Adds an emergency being attended (tests and previews).
  void addEmergency(int patientId, String serviceId) =>
      _visits.add(SampleVisit(id: _visits.length + 1, patientId: patientId, serviceId: serviceId, isEmergency: true));

  TodayVisit _todayVisit(SampleVisit v) => TodayVisit(
    visitId: v.id,
    queueLabel: v.label,
    patientName: patientById(v.patientId).fullName,
    serviceName: _services.firstWhere((s) => s.id == v.serviceId).name,
    status: v.status,
    isEmergency: v.isEmergency,
  );

  @override
  Future<CloseDayPreview> closeDayPreview() async {
    final open = _visits.where((v) => v.status == 'active');
    return CloseDayPreview(
      toNoShow: [
        for (final b in _bookings)
          if (b.status == 'booked' && !b.needsReschedule) b,
      ],
      keptForReschedule: [
        for (final b in _bookings)
          if (b.status == 'booked' && b.needsReschedule) b,
      ],
      toIncomplete: [
        for (final v in open)
          if (!v.isEmergency) _todayVisit(v),
      ],
      emergencies: [
        for (final v in open)
          if (v.isEmergency) _todayVisit(v),
      ],
      inService: [
        for (final v in open)
          if (v.inService) v.label ?? 'Emergency',
      ],
    );
  }

  @override
  Future<int> closeDay() async {
    if (_visits.any((v) => v.status == 'active' && v.inService)) {
      throw const QueueActionException('A patient is still being served');
    }
    var n = 0;
    for (final v in _visits) {
      if (v.status == 'active' && !v.isEmergency) {
        v.status = 'incomplete';
        n++;
      }
    }
    for (var i = 0; i < _bookings.length; i++) {
      final b = _bookings[i];
      if (b.status == 'booked' && !b.needsReschedule) _bookings[i] = b.copyWith(status: 'no_show');
    }
    _changed();
    return n;
  }

  @override
  Future<List<Outage>> outages() async => [..._outages]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  @override
  Future<Outage> recordOutage({required DateTime startedAt, required DateTime endedAt, String? reason}) async {
    if (!endedAt.isAfter(startedAt)) throw const QueueActionException('The end must be after the start');
    final o = Outage(
      id: _outages.length + 1,
      startedAt: startedAt,
      endedAt: endedAt,
      reason: (reason ?? '').trim().isEmpty ? null : reason!.trim(),
    );
    _outages.add(o);
    return o;
  }

  @override
  Future<List<EncodedVisit>> encodedVisits(int outageId) async => [
    for (final e in _encoded)
      if (e.outageId == outageId) e.line,
  ]..sort((a, b) => a.arrivedAt.compareTo(b.arrivedAt));

  @override
  Future<EncodedVisit> encode({
    required int patientId,
    required String serviceId,
    required int outageId,
    required DateTime visitDate,
    required String paperNo,
    required DateTime arrivedAt,
    DateTime? completedAt,
  }) async {
    if (visitDate.isAfter(rhuToday())) throw const QueueActionException('The visit date is in the future');
    // Like visits_one_per_day in the database: one visit per patient per day.
    final name = patientById(patientId).fullName;
    bool sameDay(DateTime d) => d.year == visitDate.year && d.month == visitDate.month && d.day == visitDate.day;
    final today = rhuToday();
    if (_encoded.any((e) => e.line.patientName == name && sameDay(e.line.arrivedAt)) ||
        (sameDay(today) && _visits.any((v) => v.patientId == patientId))) {
      throw const QueueActionException(
        'This patient already has a visit on that day. Check the paper log for a repeated line.',
      );
    }
    final line = EncodedVisit(
      visitId: 900 + _encoded.length + 1,
      paperNo: paperNo.trim(),
      patientName: patientById(patientId).fullName,
      serviceName: _services.firstWhere((s) => s.id == serviceId).name,
      arrivedAt: arrivedAt,
      completedAt: completedAt,
      status: completedAt == null ? 'incomplete' : 'completed',
    );
    _encoded.add((outageId: outageId, line: line));
    return line;
  }
}

/// A visit in the sample data: enough for the counters, check-in and walk-in.
class SampleVisit {
  SampleVisit({
    required this.id,
    required this.patientId,
    required this.serviceId,
    this.label,
    this.appointmentId,
    this.priority,
    this.status = 'active',
    this.isEmergency = false,
  });

  final int id;
  final int patientId;
  final String serviceId;
  final String? label;
  final int? appointmentId;
  final String? priority;

  final bool isEmergency;

  /// `active` (in a queue), `completed`, `left`, `incomplete`.
  String status;

  /// Being served at a station now (blocks closing the day).
  bool inService = false;
}
