/// What the front desk screens show and send: patients, their PhilHealth and PWD cards,
/// priority groups, services, and the queue number a visit gets (Fig. 8, 9, 10, 13, 15, 21).
library;

import 'queue_fix.dart' show TodayVisit;

/// One patient as the desk finds them (`patients`, basic information plus the card details).
class DeskPatient {
  const DeskPatient({
    required this.id,
    required this.patientNo,
    required this.firstName,
    required this.lastName,
    this.middleName,
    this.birthdate,
    this.sex,
    this.barangay,
    this.contactNumber,
    this.guardianName,
    this.philhealthMembership,
    this.philhealthNo,
    this.isPwd = false,
    this.pwdIdNo,
    this.disabilityType,
  });

  factory DeskPatient.fromRow(Map<String, dynamic> r) {
    final b = r['barangay'] as Map?;
    return DeskPatient(
      id: (r['id'] as num).toInt(),
      patientNo: r['patient_no'] as String? ?? '',
      firstName: r['first_name'] as String? ?? '',
      lastName: r['last_name'] as String? ?? '',
      middleName: r['middle_name'] as String?,
      birthdate: DateTime.tryParse('${r['birthdate']}'),
      sex: r['sex'] as String?,
      barangay: (b?['rhu_label'] ?? b?['barangay_name']) as String?,
      contactNumber: r['contact_number'] as String?,
      guardianName: r['guardian_name'] as String?,
      philhealthMembership: r['philhealth_membership'] as String?,
      philhealthNo: r['philhealth_no'] as String?,
      isPwd: r['is_pwd'] == true,
      pwdIdNo: r['pwd_id_no'] as String?,
      disabilityType: r['disability_type'] as String?,
    );
  }

  /// The columns [DeskPatient.fromRow] reads.
  static const columns =
      'id, patient_no, first_name, middle_name, last_name, birthdate, sex, contact_number, guardian_name, '
      'philhealth_membership, philhealth_no, is_pwd, pwd_id_no, disability_type, '
      'barangay:ref_barangay(barangay_name, rhu_label)';

  final int id;
  final String patientNo;
  final String firstName;
  final String lastName;
  final String? middleName;
  final DateTime? birthdate;
  final String? sex;
  final String? barangay;
  final String? contactNumber;
  final String? guardianName;
  final String? philhealthMembership;
  final String? philhealthNo;
  final bool isPwd;
  final String? pwdIdNo;
  final String? disabilityType;

  String get fullName => '$firstName $lastName';

  int? get age {
    final b = birthdate;
    if (b == null) return null;
    final now = DateTime.now();
    var age = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) age--;
    return age;
  }

  /// Online patients only tick that they have a card; the desk checks it and types the number.
  bool get philhealthUnchecked =>
      (philhealthMembership == 'member' || philhealthMembership == 'dependent') && philhealthNo == null;
  bool get pwdUnchecked => isPwd && pwdIdNo == null;

  CardDetails get cards => CardDetails(
    philhealthMembership: philhealthMembership ?? 'unknown',
    philhealthNo: philhealthNo,
    isPwd: isPwd,
    pwdIdNo: pwdIdNo,
    disabilityType: disabilityType,
  );
}

/// PhilHealth and PWD details, checked by the desk against the card.
class CardDetails {
  const CardDetails({
    this.philhealthMembership = 'unknown',
    this.philhealthNo,
    this.isPwd = false,
    this.pwdIdNo,
    this.disabilityType,
  });

  /// `member`, `dependent`, `none` or `unknown`.
  final String philhealthMembership;
  final String? philhealthNo;
  final bool isPwd;
  final String? pwdIdNo;
  final String? disabilityType;

  bool get hasPhilhealth => philhealthMembership == 'member' || philhealthMembership == 'dependent';

  /// PWD ID and disability type only with PWD, PhilHealth number only with a membership:
  /// the same rules as the `patients` checks.
  Map<String, dynamic> toRow() => {
    'philhealth_membership': philhealthMembership,
    'philhealth_no': hasPhilhealth ? _blank(philhealthNo) : null,
    'is_pwd': isPwd,
    'pwd_id_no': isPwd ? _blank(pwdIdNo) : null,
    'disability_type': isPwd ? _blank(disabilityType) : null,
  };

  CardDetails copyWith({
    String? philhealthMembership,
    String? philhealthNo,
    bool? isPwd,
    String? pwdIdNo,
    String? disabilityType,
  }) => CardDetails(
    philhealthMembership: philhealthMembership ?? this.philhealthMembership,
    philhealthNo: philhealthNo ?? this.philhealthNo,
    isPwd: isPwd ?? this.isPwd,
    pwdIdNo: pwdIdNo ?? this.pwdIdNo,
    disabilityType: disabilityType ?? this.disabilityType,
  );
}

String? _blank(String? v) => (v ?? '').trim().isEmpty ? null : v!.trim();

/// A patient the desk registers (walk-in, emergency, outage encoding). Basic information plus cards.
class NewPatient {
  const NewPatient({
    required this.firstName,
    this.middleName,
    required this.lastName,
    this.suffix,
    required this.birthdate,
    required this.sex,
    required this.barangayCode,
    this.outsideAddress,
    this.streetPurok,
    this.contactNumber,
    this.noPhone = false,
    this.guardianName,
    this.guardianContactNumber,
    this.guardianRelationship,
    required this.cards,
  });

  final String firstName;
  final String? middleName;
  final String lastName;
  final String? suffix;
  final DateTime birthdate;
  final String sex;
  final String barangayCode;
  final String? outsideAddress;
  final String? streetPurok;
  final String? contactNumber;

  /// The database needs a contact number or a reason there is none.
  final bool noPhone;
  final String? guardianName;
  final String? guardianContactNumber;
  final String? guardianRelationship;
  final CardDetails cards;

  String get fullName => '$firstName $lastName';

  /// [channel]: `front_desk` or `outage_encoding`.
  Map<String, dynamic> toRow(String channel) => {
    'first_name': firstName.trim(),
    'middle_name': _blank(middleName),
    'last_name': lastName.trim(),
    'suffix': _blank(suffix),
    'birthdate': birthdate.toIso8601String().substring(0, 10),
    'sex': sex,
    'barangay_psgc10': barangayCode,
    'outside_address': _blank(outsideAddress),
    'street_purok': _blank(streetPurok),
    if (noPhone) 'missing_fields': {'contact_number': 'No phone'} else 'contact_number': _blank(contactNumber),
    'guardian_name': _blank(guardianName),
    'guardian_contact_number': _blank(guardianContactNumber),
    'guardian_relationship': _blank(guardianRelationship),
    'registration_channel': channel,
    ...cards.toRow(),
  };
}

/// A priority lane group (`priority_groups`): senior citizen, PWD, pregnant.
class PriorityGroup {
  const PriorityGroup({required this.code, required this.label, this.minAge});

  final String code;
  final String label;

  /// Suggested from this age (senior citizen: 60).
  final int? minAge;
}

/// A service the desk can choose. [letter] starts its queue numbers (A-014).
class DeskService {
  const DeskService({required this.serviceId, required this.name, required this.letter});

  final String serviceId;
  final String name;
  final String letter;
}

/// The queue number a visit got, to tell the patient.
class IssuedNumber {
  const IssuedNumber({required this.visitId, this.queueLabel, this.firstStation, this.isPriority = false});

  final int visitId;

  /// Null for an emergency, which is served at once without a number.
  final String? queueLabel;

  /// Where the patient goes first, for example "Vital Signs".
  final String? firstStation;
  final bool isPriority;
}

/// One of today's bookings at the front desk (`appointments` with its patient and service).
class DeskBooking {
  const DeskBooking({
    required this.appointmentId,
    required this.referenceNo,
    required this.patientId,
    required this.patientName,
    this.patientNo,
    this.birthdate,
    required this.serviceId,
    required this.serviceName,
    required this.startsAt,
    this.date,
    this.expectedAt,
    required this.status,
    this.needsReschedule = false,
    this.rescheduleReason,
    this.queueLabel,
  });

  factory DeskBooking.fromRow(Map<String, dynamic> r) {
    final p = r['patient'] as Map?;
    final s = r['service'] as Map?;
    return DeskBooking(
      appointmentId: (r['id'] as num).toInt(),
      referenceNo: r['reference_no'] as String,
      patientId: (r['patient_id'] as num).toInt(),
      patientName: [p?['first_name'], p?['last_name']].where((v) => v != null).join(' '),
      patientNo: p?['patient_no'] as String?,
      birthdate: DateTime.tryParse('${p?['birthdate']}'),
      serviceId: r['service_id'] as String,
      serviceName: (s?['name'] as String?) ?? r['service_id'] as String,
      startsAt: '${r['starts_at']}'.substring(0, 5),
      date: DateTime.tryParse('${r['appointment_date']}'),
      expectedAt: DateTime.tryParse('${r['expected_at']}')?.toLocal(),
      status: r['status'] as String,
      needsReschedule: r['needs_reschedule'] == true,
      rescheduleReason: r['needs_reschedule_reason'] as String?,
      queueLabel: r['queue_label'] as String?,
    );
  }

  /// The columns [DeskBooking.fromRow] reads.
  static const columns =
      'id, reference_no, patient_id, service_id, appointment_date, starts_at, expected_at, status, needs_reschedule, '
      'needs_reschedule_reason, queue_label, patient:patients(first_name, last_name, patient_no, birthdate), '
      'service:services(name)';

  final int appointmentId;

  /// IQ-000123: what the patient shows at the desk.
  final String referenceNo;
  final int patientId;
  final String patientName;
  final String? patientNo;
  final DateTime? birthdate;
  final String serviceId;
  final String serviceName;

  /// The slot's start, "HH:mm".
  final String startsAt;

  /// The booking's day. Check in only works on the day itself.
  final DateTime? date;

  /// When the patient is expected now, after any delay.
  final DateTime? expectedAt;

  /// `booked`, `checked_in`, `completed`, `cancelled` or `no_show`.
  final String status;

  /// Flagged by the database after a closure or a delay past closing time.
  final bool needsReschedule;
  final String? rescheduleReason;

  /// The queue number once checked in.
  final String? queueLabel;

  bool get canCheckIn => status == 'booked' && !needsReschedule;

  /// The same booking after a change (check in, sample data).
  DeskBooking copyWith({String? status, String? queueLabel}) => DeskBooking(
    appointmentId: appointmentId,
    referenceNo: referenceNo,
    patientId: patientId,
    patientName: patientName,
    patientNo: patientNo,
    birthdate: birthdate,
    serviceId: serviceId,
    serviceName: serviceName,
    startsAt: startsAt,
    date: date,
    expectedAt: expectedAt,
    status: status ?? this.status,
    needsReschedule: needsReschedule,
    rescheduleReason: rescheduleReason,
    queueLabel: queueLabel ?? this.queueLabel,
  );

  String get shownStatus => switch (status) {
    'booked' when needsReschedule => 'Please reschedule',
    'booked' => 'Booked',
    'checked_in' => 'Checked in',
    'completed' => 'Completed',
    'cancelled' => 'Cancelled',
    'no_show' => 'No-show',
    _ => status,
  };
}

/// Today's counters at the top of the front desk.
class DeskCounts {
  const DeskCounts({required this.checkedIn, required this.waiting, required this.completed});

  /// Visits today (booked and walk-in), not cancelled.
  final int checkedIn;

  /// Visits still in a station's queue.
  final int waiting;
  final int completed;
}

/// What closing the day will do (`close_day`), shown before the desk confirms.
class CloseDayPreview {
  const CloseDayPreview({
    required this.toNoShow,
    required this.keptForReschedule,
    required this.toIncomplete,
    required this.emergencies,
    required this.inService,
  });

  /// Booked today and never checked in.
  final List<DeskBooking> toNoShow;

  /// Flagged Please reschedule by the RHU: kept booked, so they are not counted as no-shows.
  final List<DeskBooking> keptForReschedule;

  /// Still in a queue: closed as Incomplete, their remaining steps Not served.
  final List<TodayVisit> toIncomplete;

  /// Emergencies stay open; they are finished under Exceptions.
  final List<TodayVisit> emergencies;

  /// Queue numbers of patients being served now. The day cannot close until they are done.
  final List<String> inService;

  bool get blocked => inService.isNotEmpty;
}

/// A time the system could not be reached (`system_outages`). Patients served then were written
/// on paper and are typed in afterwards against it.
class Outage {
  const Outage({required this.id, required this.startedAt, this.endedAt, this.reason});

  factory Outage.fromRow(Map<String, dynamic> r) => Outage(
    id: (r['id'] as num).toInt(),
    startedAt: DateTime.parse('${r['started_at']}').toLocal(),
    endedAt: DateTime.tryParse('${r['ended_at']}')?.toLocal(),
    reason: r['reason'] as String?,
  );

  final int id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final String? reason;
}

/// One paper-log line typed in (`visits` with `outage_id`). Only time in and time done are kept.
class EncodedVisit {
  const EncodedVisit({
    required this.visitId,
    required this.paperNo,
    required this.patientName,
    required this.serviceName,
    required this.arrivedAt,
    this.completedAt,
    required this.status,
  });

  factory EncodedVisit.fromRow(Map<String, dynamic> r) {
    final p = r['patient'] as Map?;
    return EncodedVisit(
      visitId: (r['id'] as num).toInt(),
      paperNo: r['paper_queue_no'] as String? ?? '',
      patientName: [p?['first_name'], p?['last_name']].where((v) => v != null).join(' '),
      serviceName: ((r['service'] as Map?)?['name'] as String?) ?? '${r['initial_service_id'] ?? ''}',
      arrivedAt: DateTime.parse('${r['arrived_at']}').toLocal(),
      completedAt: DateTime.tryParse('${r['completed_at']}')?.toLocal(),
      status: r['status'] as String,
    );
  }

  static const columns =
      'id, paper_queue_no, arrived_at, completed_at, status, initial_service_id, '
      'patient:patients(first_name, last_name), service:services!visits_initial_service_id_fkey(name)';

  final int visitId;
  final String paperNo;
  final String patientName;
  final String serviceName;
  final DateTime arrivedAt;
  final DateTime? completedAt;

  /// `completed`, or `incomplete` when the line has no time done.
  final String status;
}
