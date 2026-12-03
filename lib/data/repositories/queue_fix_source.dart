import '../models/desk.dart' show IssuedNumber;
import '../models/queue_fix.dart';

/// Where Exceptions and Corrections get their data and send their actions: emergencies,
/// patients who left, disruptions, and fixes to a visit's steps. [SupabaseQueueFixSource] is the
/// real one; [SampleQueueFixSource] works without a database. Every change needs a reason, and the
/// database keeps it in the history. A refusal comes back as a `QueueActionException` in plain words.
abstract class QueueFixSource {
  bool get isSample;

  /// Fires when visits, queue steps or disruptions change (Realtime).
  Stream<void> changes();

  /// The visit with this queue number today, or on [date] (admins only); null when there is none.
  Future<TodayVisit?> findVisit(String queueLabel, {DateTime? date});

  // ---------------------------------------------------------------- Exceptions (Fig. 11)

  /// `close_visit` as `left`: the patient went home; their remaining steps are cancelled.
  Future<void> markLeft(int visitId, String reason);

  /// Today's emergencies still being attended.
  Future<List<TodayVisit>> openEmergencies();

  /// `record_emergency`: served at once, without a queue number. With [expectedMinutes] the line
  /// behind it is marked delayed until the emergency is finished.
  Future<IssuedNumber> recordEmergency({
    required int patientId,
    required String serviceId,
    String? stationId,
    int? expectedMinutes,
  });

  /// `close_visit` as `completed` for an emergency.
  Future<void> finishEmergency(int visitId, String reason);

  /// Disruptions not yet ended (emergencies are listed with the emergencies).
  Future<List<Disruption>> openDisruptions();

  /// `start_disruption`. [stationId] null means the whole RHU (desk and admin).
  Future<void> startDisruption({
    required String kind,
    required String message,
    String? stationId,
    required bool stopCalls,
    int? expectedMinutes,
  });

  /// `update_disruption` with a new estimate, counted from now.
  Future<void> changeEstimate(int id, int minutes);

  /// `update_disruption` without minutes: the disruption is over.
  Future<void> endDisruption(int id);

  // ---------------------------------------------------------------- Corrections (Fig. 12)

  /// The visit's history, newest first.
  Future<List<QueueEvent>> history(int visitId);

  /// `requeue_patient` to the original place in the line.
  Future<void> putBack(int entryId, String reason);

  /// `reopen_step`: a finished step is opened again.
  Future<void> reopen(int entryId, String reason);
}
