import '../models/service_record.dart';

/// Where the "Serving a patient" screen (Fig. 12) reads the visit and saves each station's record.
/// [SupabaseServiceRecordSource] is the real one; [SampleServiceRecordSource] works without a database.
///
/// The database decides who may do what (row level security and the `public` wrapper functions);
/// a refusal comes back as a `QueueActionException` in plain words.
abstract class ServiceRecordSource {
  /// True while the data is made up.
  bool get isSample;

  /// The visit as [stationId] sees it, with every record this login may read.
  Future<ServiceRecord> record(int visitId, String stationId);

  /// The diagnosis categories to choose from (`ref_morbidity_fhsis42`, active ones).
  Future<List<DiagnosisCategory>> diagnosisCategories();

  /// Active services, for "Add another service".
  Future<List<ServiceOption>> services();

  /// Saves Station 1. Changing a saved record needs [correctionReason] (database rule).
  Future<void> saveVitals(int visitId, VitalSigns vitals, {String? correctionReason});

  /// Saves Station 2. Changing a saved record needs [correctionReason].
  Future<void> saveAssessment(int visitId, AssessmentRecord record, {String? correctionReason});

  /// Saves the Consultation record and its diagnosis category. Changing either needs [correctionReason].
  Future<void> saveConsultation(int visitId, ConsultationRecord record, {String? correctionReason});

  /// Saves the Pharmacy record. Changing it needs [correctionReason].
  Future<void> saveMedicineGiven(int visitId, bool given, {String? correctionReason});

  /// `add_visit_service(visit_id, service_id)`: the service's stations join the route, same number.
  Future<void> addService(int visitId, String serviceId);

  /// `refer_patient(visit_id, facility, reason)`: the visit ends here; remaining steps are cancelled.
  Future<void> refer(int visitId, {required String facility, required String reason});

  /// `complete_step(entry_id)`: the number moves to the next station, or the visit is completed.
  Future<void> finishStep(int entryId);
}
