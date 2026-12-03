import '../models/new_account.dart';
import '../models/patient_portal.dart';
import 'patient_portal_repository.dart';
import 'patient_repository.dart';

/// Made-up data for the patient's own pages, for building and showing them before the RHU has data.
/// Everyone is a made-up person. It behaves like the real thing in memory: booking, cancelling, rescheduling,
/// adding a family member and editing all change what the pages show, and nothing is saved anywhere.
class SamplePatientPortalSource implements PatientPortalSource {
  SamplePatientPortalSource({bool withAppointments = true, bool withFamily = true}) {
    final today = rhuToday();
    _people = [
      _holder,
      if (withFamily)
        Person(
          id: 2,
          patientNo: 'P-000002',
          firstName: 'Mika',
          lastName: 'Reyes',
          relationship: 'child',
          birthdate: DateTime(today.year - 3, 3, 4),
          sex: 'F',
          contactNumber: '09170000001',
          barangayCode: 'b01',
          guardianName: 'Ana Reyes',
          guardianContactNumber: '09170000001',
          guardianRelationship: 'Parent',
        ),
    ];
    if (withAppointments) {
      AppointmentItem make(
        int n,
        Person p,
        String service,
        String serviceId,
        int days,
        String time,
        String status, {
        String? label,
        bool reschedule = false,
      }) {
        return AppointmentItem(
          id: n,
          referenceNo: 'IQ-${(120 + n).toString().padLeft(6, '0')}',
          patientId: p.id,
          personName: p.firstName,
          serviceId: serviceId,
          serviceName: service,
          date: today.add(Duration(days: days)),
          startsAt: time,
          status: status,
          queueLabel: label,
          needsReschedule: reschedule,
          rescheduleReason: reschedule ? 'The RHU closed this slot. Please choose another time.' : null,
        );
      }

      _appointments = [
        make(3, _people.first, 'General Medicine / Consultation', 'S01', 0, '09:00', 'booked', label: 'A-016'),
        make(4, _people.first, 'Dental', 'S06', 6, '08:00', 'booked', label: 'F-001', reschedule: true),
        make(2, _people.first, 'Prenatal and Postnatal Check-up', 'S05', -35, '10:00', 'completed', label: 'E-004'),
        make(1, _people.first, 'Laboratory', 'S09', -60, '09:00', 'cancelled', label: 'K-002'),
      ];
    }
  }

  static final _holder = Person(
    id: 1,
    patientNo: 'P-000001',
    firstName: 'Ana',
    lastName: 'Reyes',
    relationship: 'self',
    birthdate: DateTime(1990, 5, 12),
    sex: 'F',
    contactNumber: '09170000001',
    barangayCode: 'b01',
  );

  late List<Person> _people;
  List<AppointmentItem> _appointments = [];
  final _slotsTaken = <String, int>{};
  var _nextId = 10;
  AccountInfo _account = const AccountInfo(
    email: 'ana.sample@example.com',
    username: 'ana.sample',
    mobileNumber: '+639170000001',
  );

  @override
  bool get isSample => true;

  static const _services = [
    BookableService(
      id: 'S01',
      name: 'General Medicine / Consultation',
      description: 'Check-up for illness, cough, cold, fever or body pain.',
      scheduleNote: 'Monday to Friday',
    ),
    BookableService(
      id: 'S03',
      name: 'Immunization of Babies',
      description: 'Routine vaccines for babies and young children.',
      scheduleNote: 'Wednesday',
      maxAge: 5,
    ),
    BookableService(
      id: 'S05',
      name: 'Prenatal and Postnatal Check-up',
      description: 'Check-up before and after giving birth.',
      scheduleNote: 'Tuesday and Thursday',
    ),
    BookableService(
      id: 'S06',
      name: 'Dental',
      description: 'Tooth extraction and dental check-up.',
      scheduleNote: 'Monday to Friday',
    ),
    BookableService(
      id: 'S07',
      name: 'Animal Bite',
      description: 'Anti-rabies vaccine after an animal bite.',
      scheduleNote: 'Monday to Friday',
      isUrgent: true,
      urgentMessage: 'A fresh animal bite needs care at once. Come to the RHU now.',
    ),
  ];

  static const _purposes = [
    VisitPurpose(code: 'checkup', label: 'Check-up / consultation', serviceId: 'S01'),
    VisitPurpose(code: 'cough_cold', label: 'Cough, cold or fever, and wants medicine', serviceId: 'S01'),
    VisitPurpose(code: 'other_illness', label: 'Other illness or body pain', serviceId: 'S01', asksDetails: true),
    VisitPurpose(code: 'baby_vaccine', label: 'Vaccination of a baby', serviceId: 'S03'),
    VisitPurpose(code: 'prenatal', label: 'Pregnancy or after-birth check-up', serviceId: 'S05'),
    VisitPurpose(code: 'tooth', label: 'Tooth problem', serviceId: 'S06'),
    VisitPurpose(code: 'bite_new', label: 'Animal bite, new', serviceId: 'S07', isUrgent: true),
  ];

  @override
  Future<List<Person>> family() async => List.of(_people);

  @override
  Future<List<Barangay>> barangays() async => const [
    (code: 'b01', name: 'Zone 1', isOutside: false),
    (code: 'b02', name: 'Zone 2', isOutside: false),
    (code: 'b03', name: 'San Jose', isOutside: false),
    (code: 'b99', name: 'Outside Luisiana', isOutside: true),
  ];

  @override
  Future<BookingCatalog> catalog() async =>
      const BookingCatalog(services: _services, purposes: _purposes, closedWeekdays: {6, 7});

  static const _slotTimes = [
    ('08:00', '09:00', 0),
    ('09:00', '10:00', 3),
    ('10:00', '11:00', 5),
    ('13:00', '14:00', 6),
  ];

  @override
  Future<List<SlotOption>> slots(String serviceId, DateTime date) async => [
    for (final (i, t) in _slotTimes.indexed)
      SlotOption(
        slotId: i + 1,
        startsAt: t.$1,
        endsAt: t.$2,
        slotsLeft: (t.$3 - (_slotsTaken['${i + 1}-${BookingCatalog.dateKey(date)}'] ?? 0)).clamp(0, 99),
        estimatedTime: t.$3 == 0 ? null : t.$1.replaceFirst(':00', ':24'),
      ),
  ];

  void _checkFree(Person person, String serviceId, DateTime date, {int? ignore}) {
    final clash = _appointments.any(
      (a) =>
          a.id != ignore &&
          a.patientId == person.id &&
          a.serviceId == serviceId &&
          a.isUpcoming &&
          BookingCatalog.dateKey(a.date) == BookingCatalog.dateKey(date),
    );
    if (clash) throw const PortalException('This person already has a booking for that service on that day.');
  }

  @override
  Future<AppointmentItem> book({
    required Person person,
    required String serviceId,
    required String purposeCode,
    required SlotOption slot,
    required DateTime date,
    String? details,
  }) async {
    _checkFree(person, serviceId, date);
    if (slot.isFull) throw const PortalException('That time slot was just filled. Please choose another one.');
    final key = '${slot.slotId}-${BookingCatalog.dateKey(date)}';
    _slotsTaken[key] = (_slotsTaken[key] ?? 0) + 1;
    final service = _services.firstWhere((s) => s.id == serviceId);
    final n = _nextId++;
    final item = AppointmentItem(
      id: n,
      referenceNo: 'IQ-${(120 + n).toString().padLeft(6, '0')}',
      patientId: person.id,
      personName: person.firstName,
      serviceId: serviceId,
      serviceName: service.name,
      date: date,
      startsAt: slot.startsAt,
      status: 'booked',
      queueLabel: '${service.name[0]}-${(n % 20).toString().padLeft(3, '0')}',
      isUrgent: service.isUrgent,
      estimatedTime: slot.estimatedTime,
    );
    _appointments = [item, ..._appointments];
    return item;
  }

  @override
  Future<List<AppointmentItem>> appointments() async {
    final list = List.of(_appointments)..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  void _replace(AppointmentItem old, AppointmentItem next) =>
      _appointments = [for (final a in _appointments) a.id == old.id ? next : a];

  @override
  Future<void> cancel(AppointmentItem a) async => _replace(
    a,
    AppointmentItem(
      id: a.id,
      referenceNo: a.referenceNo,
      patientId: a.patientId,
      personName: a.personName,
      serviceId: a.serviceId,
      serviceName: a.serviceName,
      date: a.date,
      startsAt: a.startsAt,
      status: 'cancelled',
      queueLabel: a.queueLabel,
    ),
  );

  @override
  Future<void> reschedule(AppointmentItem a, {required SlotOption slot, required DateTime date}) async {
    if (slot.isFull) throw const PortalException('That time slot was just filled. Please choose another one.');
    _replace(
      a,
      AppointmentItem(
        id: a.id,
        referenceNo: a.referenceNo,
        patientId: a.patientId,
        personName: a.personName,
        serviceId: a.serviceId,
        serviceName: a.serviceName,
        date: date,
        startsAt: slot.startsAt,
        status: 'booked',
        queueLabel: a.queueLabel,
      ),
    );
  }

  @override
  Future<Person> addFamilyMember(Map<String, dynamic> details, {required String consentBy}) async {
    final person = Person.fromRow({
      ...details,
      'id': _nextId++,
      'patient_no': 'P-${(_nextId).toString().padLeft(6, '0')}',
    });
    _people = [..._people, person];
    return person;
  }

  @override
  Future<void> updatePerson(int id, Map<String, dynamic> details) async {
    _people = [
      for (final p in _people)
        p.id == id
            ? Person.fromRow({
                'id': p.id,
                'patient_no': p.patientNo,
                'relationship_to_holder': p.relationship,
                'first_name': p.firstName,
                'last_name': p.lastName,
                'middle_name': p.middleName,
                'suffix': p.suffix,
                'birthdate': p.birthdate?.toIso8601String(),
                'sex': p.sex,
                'contact_number': p.contactNumber,
                'barangay_psgc10': p.barangayCode,
                'street_purok': p.streetPurok,
                'outside_address': p.outsideAddress,
                'guardian_name': p.guardianName,
                'guardian_contact_number': p.guardianContactNumber,
                'guardian_relationship': p.guardianRelationship,
                ...details,
              })
            : p,
    ];
  }

  late final List<PastVisit> _visits = [
    PastVisit(
      id: 1,
      personName: _people.first.firstName,
      date: rhuToday().subtract(const Duration(days: 20)),
      serviceName: 'General Consultation',
      status: 'completed',
      queueLabel: 'A-014',
    ),
    PastVisit(
      id: 2,
      personName: _people.last.firstName,
      date: rhuToday().subtract(const Duration(days: 45)),
      serviceName: 'Immunization',
      status: 'completed',
      queueLabel: 'C-003',
    ),
  ];

  final List<PrivacyRequest> _requests = [];

  @override
  Future<List<PastVisit>> pastVisits() async => _visits;

  @override
  Future<List<PrivacyRequest>> privacyRequests() async => List.of(_requests.reversed);

  @override
  Future<void> submitPrivacyRequest({
    required Person person,
    required String type,
    String? note,
    required Person holder,
  }) async {
    _requests.add(
      PrivacyRequest(
        id: _requests.length + 1,
        personName: person.firstName,
        type: type,
        status: 'received',
        requestedAt: DateTime.now(),
        notes: note,
      ),
    );
  }

  @override
  Future<AccountInfo> account() async => _account;

  @override
  Future<void> updateLogin({String? username, String? mobileNumber}) async {
    _account = AccountInfo(
      email: _account.email,
      username: (username ?? '').isEmpty ? null : username,
      mobileNumber: (mobileNumber ?? '').isEmpty ? null : toLoginMobile(mobileNumber!),
    );
  }

  /// Set to true to try the "working on paper" notice with sample data.
  bool onPaper = false;

  @override
  Future<bool> workingOnPaper() async => onPaper;

  @override
  Future<void> changePassword({required String currentPassword, required String newPassword}) async {
    // Sample data accepts any current password except this one, so the wrong-password message can be tried.
    if (currentPassword == 'wrong-password') throw const PortalException('Your current password is not correct.');
  }
}
