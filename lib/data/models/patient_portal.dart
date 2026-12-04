/// What the patient's own pages show: family members, booking choices, appointments, login details.
/// Written by Jane for J5 and J7; Daniel reviews.
///
/// Built from rows a patient may already read under RLS: `patients`, `appointments`, `services`,
/// `visit_purposes`, `rhu_hours`, `calendar_exceptions`, `user_profiles` and `get_slot_availability()`.
library;

import '../../core/i18n/language.dart';

/// A message that is safe to show the patient as it is (the database words its own rule errors plainly).
class PortalException implements Exception {
  const PortalException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One person under the login: the account holder or a family member. Each has their own patient number.
class Person {
  const Person({
    required this.id,
    required this.patientNo,
    required this.firstName,
    required this.lastName,
    required this.relationship,
    this.middleName,
    this.suffix,
    this.birthdate,
    this.sex,
    this.contactNumber,
    this.barangayCode,
    this.streetPurok,
    this.outsideAddress,
    this.guardianName,
    this.guardianContactNumber,
    this.guardianRelationship,
  });

  final int id;
  final String patientNo, firstName, lastName;

  /// Database `relationship_to_holder`: self, child, spouse, parent, sibling, grandchild, grandparent, ward, other.
  final String relationship;
  final String? middleName, suffix, sex, contactNumber, barangayCode, streetPurok, outsideAddress;
  final String? guardianName, guardianContactNumber, guardianRelationship;
  final DateTime? birthdate;

  bool get isHolder => relationship == 'self';

  String get fullName => [firstName, middleName, lastName, suffix].where((p) => (p ?? '').trim().isNotEmpty).join(' ');

  int? ageOn(DateTime today) {
    final b = birthdate;
    if (b == null) return null;
    var age = today.year - b.year;
    if (today.month < b.month || (today.month == b.month && today.day < b.day)) age--;
    return age;
  }

  bool isMinorOn(DateTime today) => (ageOn(today) ?? 99) < 18;

  /// "Adult" or "Below 18", as the preview shows. Exact birthdates are not needed on a list.
  String ageGroupOn(DateTime today) => birthdate == null ? '' : translate(isMinorOn(today) ? 'Below 18' : 'Adult');

  String get relationshipLabel => translate(_relationshipWords);

  String get _relationshipWords => switch (relationship) {
    'self' => 'Myself',
    'child' => 'Child',
    'spouse' => 'Spouse',
    'parent' => 'Parent',
    'sibling' => 'Sibling',
    'grandchild' => 'Grandchild',
    'grandparent' => 'Grandparent',
    'ward' => 'Ward',
    _ => 'Other',
  };

  /// Choices when adding a family member ('self' is the account holder, never chosen).
  static const relationshipChoices = [
    ('child', 'Child'),
    ('spouse', 'Spouse'),
    ('parent', 'Parent'),
    ('sibling', 'Sibling'),
    ('grandchild', 'Grandchild'),
    ('grandparent', 'Grandparent'),
    ('ward', 'Ward'),
    ('other', 'Other'),
  ];

  factory Person.fromRow(Map<String, dynamic> r) {
    String? text(String key) {
      final v = '${r[key] ?? ''}'.trim();
      return v.isEmpty ? null : v;
    }

    return Person(
      id: (r['id'] as num).toInt(),
      patientNo: '${r['patient_no'] ?? ''}',
      firstName: text('first_name') ?? '',
      lastName: text('last_name') ?? '',
      relationship: text('relationship_to_holder') ?? 'other',
      middleName: text('middle_name'),
      suffix: text('suffix'),
      birthdate: DateTime.tryParse('${r['birthdate'] ?? ''}'),
      sex: text('sex'),
      contactNumber: text('contact_number'),
      barangayCode: text('barangay_psgc10'),
      streetPurok: text('street_purok'),
      outsideAddress: text('outside_address'),
      guardianName: text('guardian_name'),
      guardianContactNumber: text('guardian_contact_number'),
      guardianRelationship: text('guardian_relationship'),
    );
  }
}

/// What the patient says the visit is for (`visit_purposes`). Suggests a service.
class VisitPurpose {
  const VisitPurpose({
    required this.code,
    required this.label,
    this.serviceId,
    this.asksDetails = false,
    this.isUrgent = false,
  });

  final String code, label;
  final String? serviceId;

  /// The patient must describe the reason (for example "Other illness or body pain").
  final bool asksDetails;
  final bool isUrgent;
}

/// A service the patient can book online (`services`).
class BookableService {
  const BookableService({
    required this.id,
    required this.name,
    this.description,
    this.scheduleNote,
    this.isUrgent = false,
    this.urgentMessage,
    this.minAge,
    this.maxAge,
  });

  final String id, name;
  final String? description, scheduleNote, urgentMessage;
  final bool isUrgent;
  final int? minAge, maxAge;

  /// Whether a person of this age is expected for the service (immunization of babies, and so on).
  bool fitsAge(int? age) => age == null || ((minAge == null || age >= minAge!) && (maxAge == null || age <= maxAge!));
}

/// Everything the booking steps need before a date is chosen.
class BookingCatalog {
  const BookingCatalog({
    required this.services,
    required this.purposes,
    this.windowDays = defaultWindowDays,
    this.closedWeekdays = const {},
    this.closedDates = const {},
  });

  /// Placeholder until the RHU confirms `system_settings.booking_window_days`.
  /// Patients cannot read system_settings under RLS, so the page uses this and the database still enforces its own.
  static const defaultWindowDays = 30;

  final List<BookableService> services;
  final List<VisitPurpose> purposes;
  final int windowDays;

  /// ISO weekdays (1 Monday to 7 Sunday) when the RHU is closed (`rhu_hours.is_open = false`).
  final Set<int> closedWeekdays;

  /// Holidays and closures for the whole RHU, as `yyyy-mm-dd`.
  final Set<String> closedDates;

  BookableService? serviceById(String? id) => services.where((s) => s.id == id).firstOrNull;

  static String dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Greyed out in the date picker: past days, beyond the window, closed weekdays, holidays.
  bool isOpenDate(DateTime day, DateTime today) {
    final d = DateTime(day.year, day.month, day.day);
    final t = DateTime(today.year, today.month, today.day);
    if (d.isBefore(t) || d.isAfter(t.add(Duration(days: windowDays)))) return false;
    return !closedWeekdays.contains(d.weekday) && !closedDates.contains(dateKey(d));
  }
}

/// One bookable time slot on a date (`get_slot_availability`).
class SlotOption {
  const SlotOption({
    required this.slotId,
    required this.startsAt,
    required this.endsAt,
    required this.slotsLeft,
    this.estimatedTime,
  });

  final int slotId;

  /// "HH:mm" or "HH:mm:ss", as the database gives a `time`.
  final String startsAt, endsAt;
  final int slotsLeft;
  final String? estimatedTime;

  bool get isFull => slotsLeft <= 0;

  factory SlotOption.fromRow(Map<String, dynamic> r) => SlotOption(
    slotId: (r['slot_id'] as num).toInt(),
    startsAt: '${r['starts_at']}',
    endsAt: '${r['ends_at']}',
    slotsLeft: (r['slots_left'] as num?)?.toInt() ?? 0,
    estimatedTime: r['estimated_time'] == null ? null : '${r['estimated_time']}',
  );
}

/// One booking of the account holder or a family member.
class AppointmentItem {
  const AppointmentItem({
    required this.id,
    required this.referenceNo,
    required this.patientId,
    required this.personName,
    required this.serviceId,
    required this.serviceName,
    required this.date,
    required this.startsAt,
    required this.status,
    this.queueLabel,
    this.needsReschedule = false,
    this.rescheduleReason,
    this.isUrgent = false,
    this.estimatedTime,
  });

  final int id, patientId;
  final String referenceNo, personName, serviceId, serviceName, startsAt;

  /// Calendar day of the appointment (time part is ignored).
  final DateTime date;

  /// Database `appointment_status`: booked, checked_in, completed, cancelled, no_show.
  final String status;
  final String? queueLabel, rescheduleReason, estimatedTime;
  final bool needsReschedule, isUrgent;

  /// The patient may only move or cancel an upcoming booking that is not checked in.
  bool get canChange => status == 'booked';

  /// Still to come, or the patient still has to choose a new time. A booking of an earlier day belongs to the past.
  bool get isUpcoming =>
      (status == 'booked' || status == 'checked_in') &&
      ((needsReschedule && status == 'booked') || !DateTime(date.year, date.month, date.day).isBefore(rhuToday()));

  /// Words on screen. A closed slot shows "Please reschedule" until the patient picks a new one.
  String get statusLabel => needsReschedule && status == 'booked'
      ? 'Please reschedule'
      : switch (status) {
          'booked' => 'Booked',
          'checked_in' => 'Checked in',
          'completed' => 'Completed',
          'cancelled' => 'Cancelled',
          'no_show' => 'No-show',
          _ => status,
        };

  /// Status as the theme's colour table names it (`QueueStatusColors.forStatus`).
  /// Calm on the patient pages: amber ("called") when the patient needs to act, grey when it is over.
  /// Red is kept for the staff screens, where a skipped patient needs attention.
  String get colourKey => needsReschedule && status == 'booked'
      ? 'called'
      : switch (status) {
          'booked' => 'waiting',
          'checked_in' => 'in_service',
          _ => 'completed',
        };

  factory AppointmentItem.fromRow(Map<String, dynamic> r, {required String personName}) => AppointmentItem(
    id: (r['id'] as num).toInt(),
    referenceNo: '${r['reference_no']}',
    patientId: (r['patient_id'] as num).toInt(),
    personName: personName,
    serviceId: '${r['service_id']}',
    serviceName: '${r['service']?['name'] ?? ''}',
    date: DateTime.parse('${r['appointment_date']}'),
    startsAt: '${r['starts_at']}',
    status: '${r['status']}',
    queueLabel: r['queue_label'] as String?,
    needsReschedule: r['needs_reschedule'] == true,
    rescheduleReason: r['needs_reschedule_reason'] as String?,
    isUrgent: r['is_urgent'] == true,
  );
}

/// What the account holder can change about the login itself.
class AccountInfo {
  const AccountInfo({required this.email, this.username, this.mobileNumber});

  final String email;
  final String? username, mobileNumber;
}

/// Today's calendar day at the RHU (Philippine time, UTC+8), as the database counts days.
DateTime rhuToday() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(now.year, now.month, now.day);
}

/// One finished or ongoing visit of the account holder or a family member (Past visits).
/// Basic facts only: clinical details stay with the health staff and never reach this page.
class PastVisit {
  const PastVisit({
    required this.id,
    required this.personName,
    required this.date,
    required this.serviceName,
    required this.status,
    this.queueLabel,
  });

  factory PastVisit.fromRow(Map<String, dynamic> r) => PastVisit(
    id: (r['id'] as num).toInt(),
    personName: [r['patients']?['first_name'], r['patients']?['last_name']].where((x) => x != null).join(' '),
    date: DateTime.parse('${r['visit_date']}'),
    serviceName: '${r['service']?['name'] ?? ''}',
    status: '${r['status']}',
    queueLabel: r['queue_label'] as String?,
  );

  final int id;
  final String personName, serviceName, status;
  final DateTime date;
  final String? queueLabel;

  /// Database `visit_status` in words.
  String get statusLabel => switch (status) {
    'active' => 'In progress',
    'completed' => 'Completed',
    'cancelled' => 'Cancelled',
    'left' => 'Left before being served',
    'referred' => 'Referred to another facility',
    'incomplete' => 'Not finished',
    _ => status,
  };
}

/// The four Data Privacy Act requests a patient can make, as the database names them.
const privacyRequestTypes = {
  'withdraw_consent': 'Withdraw consent',
  'erase_data': 'Delete my data',
  'correct_data': 'Correct my data',
  'copy_of_data': 'Get a copy of my data',
};

/// One request the patient made, with where it stands.
class PrivacyRequest {
  const PrivacyRequest({
    required this.id,
    required this.personName,
    required this.type,
    required this.status,
    required this.requestedAt,
    this.notes,
  });

  factory PrivacyRequest.fromRow(Map<String, dynamic> r) => PrivacyRequest(
    id: (r['id'] as num).toInt(),
    personName: [r['patients']?['first_name'], r['patients']?['last_name']].where((x) => x != null).join(' '),
    type: '${r['request_type']}',
    status: '${r['status']}',
    requestedAt: DateTime.parse('${r['requested_at']}').toLocal(),
    notes: r['notes'] as String?,
  );

  final int id;
  final String personName, type, status;
  final DateTime requestedAt;
  final String? notes;

  String get typeLabel => privacyRequestTypes[type] ?? type;

  /// Patient-facing words: Pending, Done or Declined.
  String get statusLabel => switch (status) {
    'completed' => 'Done',
    'rejected' => 'Declined',
    _ => 'Pending',
  };

  bool get isPending => statusLabel == 'Pending';
}
