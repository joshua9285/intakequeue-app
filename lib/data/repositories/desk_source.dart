import '../models/desk.dart';
import '../models/patient_portal.dart' show BookingCatalog, SlotOption;
import 'patient_repository.dart' show Barangay;

/// Where the front desk screens get their data and send their actions (Front desk, Check in,
/// Walk-in, Close the day, Outage log). [SupabaseDeskSource] is the real one;
/// [SampleDeskSource] works without a database. The database decides who may do what;
/// a refusal comes back as a `QueueActionException` in plain words.
abstract class DeskSource {
  /// True while the data is made up.
  bool get isSample;

  /// Active patients whose name or patient no. contains every word of [name], max 20.
  Future<List<DeskPatient>> findPatients(String name, {DateTime? birthdate});

  /// Inserts the `patients` row only. Consent comes next ([recordConsent]); a visit is refused without it.
  Future<DeskPatient> addPatient(NewPatient patient, {String channel = 'front_desk'});

  /// The data privacy consent, read to the patient (or guardian) at the desk by the current staff member.
  Future<void> recordConsent(
    int patientId, {
    required String grantedBy,
    required bool isGuardian,
    String channel = 'front_desk',
  });

  /// [addPatient] then [recordConsent]. Screens use the two steps, so a failed consent is retried
  /// without adding the patient twice.
  Future<DeskPatient> registerPatient(NewPatient patient, {String channel = 'front_desk'}) async {
    final saved = await addPatient(patient, channel: channel);
    final guardian = (patient.guardianName ?? '').trim();
    await recordConsent(
      saved.id,
      grantedBy: guardian.isEmpty ? patient.fullName : guardian,
      isGuardian: guardian.isNotEmpty,
      channel: channel,
    );
    return saved;
  }

  /// PhilHealth and PWD details after the desk has seen the card.
  Future<void> saveCards(int patientId, CardDetails cards);

  Future<List<PriorityGroup>> priorityGroups();

  Future<List<Barangay>> barangays();

  // ---------------------------------------------------------------- Front desk (Fig. 8, 9, 13)

  /// Fires when bookings, visits or disruptions change, so the desk reloads (Realtime).
  Stream<void> changes();

  /// Today's bookings in slot order, every status.
  Future<List<DeskBooking>> todaysBookings();

  Future<DeskCounts> todaysCounts();

  /// Services, visit purposes and closed days: the same choices as the patient's booking page.
  Future<BookingCatalog> catalog();

  /// Open places per slot (`get_slot_availability`).
  Future<List<SlotOption>> slots(String serviceId, DateTime date);

  /// A desk booking (Fig. 13), for a patient without a phone or one who must rebook.
  Future<DeskBooking> book({
    required int patientId,
    required String serviceId,
    required String purposeCode,
    required int slotId,
    required DateTime date,
  });

  // ---------------------------------------------------------------- Check in (Fig. 8, 10)

  /// The booking with this reference number, any day and any status; null when there is none.
  Future<DeskBooking?> findBooking(String referenceNo);

  /// ` iq-000123 `, `IQ000123` and `123` all mean `IQ-000123`. Anything without digits stays as typed.
  static String normaliseReference(String input) {
    final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return input.trim().toUpperCase();
    return 'IQ-${digits.padLeft(6, '0')}';
  }

  Future<DeskPatient> patient(int id);

  /// `check_in_appointment`: opens today's visit and gives its queue number.
  /// [priority] is a `priority_groups` code confirmed by the desk, or null.
  Future<IssuedNumber> checkIn(int appointmentId, {String? priority});

  // ---------------------------------------------------------------- Walk-in (Fig. 9, 10)

  /// Services with walk-in places today: an active schedule for today's weekday and no closure
  /// (the same rule `register_walk_in` checks).
  Future<List<DeskService>> servicesToday();

  /// `register_walk_in`. [visitType] is `new` or `returning`.
  Future<IssuedNumber> walkIn(int patientId, String serviceId, {String? priority, String? visitType, String? reason});

  /// Every active service, scheduled today or not: an emergency is served whatever the schedule.
  Future<List<DeskService>> services();

  // ---------------------------------------------------------------- Close the day (Fig. 15)

  /// What `close_day` would change today, by the same rules.
  Future<CloseDayPreview> closeDayPreview();

  /// `close_day` for today. Returns how many visits were closed as Incomplete.
  Future<int> closeDay();

  // ---------------------------------------------------------------- Outage log (Fig. 21)

  /// The latest outages, newest first (20).
  Future<List<Outage>> outages();

  Future<Outage> recordOutage({required DateTime startedAt, required DateTime endedAt, String? reason});

  /// The paper-log lines typed in for an outage, in arrival order.
  Future<List<EncodedVisit>> encodedVisits(int outageId);

  /// `encode_outage_visit`. Without [completedAt] the visit is saved as Incomplete.
  Future<EncodedVisit> encode({
    required int patientId,
    required String serviceId,
    required int outageId,
    required DateTime visitDate,
    required String paperNo,
    required DateTime arrivedAt,
    DateTime? completedAt,
  });
}
