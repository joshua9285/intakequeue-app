import '../models/station_queue.dart';

/// Where the station-queue screen gets its numbers and sends its actions.
/// [SupabaseStationQueueSource] is the real one; [SampleStationQueueSource] works without a database.
///
/// Every action maps to a `public` wrapper function of the database (queue_functions migration).
/// The database decides who may do what; a refusal comes back as a [QueueActionException].
abstract class StationQueueSource {
  /// True while the numbers are made up.
  bool get isSample;

  /// Every active station in RHU order, with its waiting count.
  Future<List<QueueStation>> stations();

  /// The stations this staff member is assigned to, or null when they may work at all of them
  /// (admin and front desk).
  Future<Set<String>?> myStationIds();

  Future<StationQueue> queue(String stationId);

  /// Fires when any queue, station (paused or not) or visit (priority) changes, so the screen reloads (Realtime).
  Stream<void> changes();

  /// `call_next_patient(station_id)`: priority first, then place in line. Returns false when no one is waiting.
  Future<bool> callNext(String stationId);

  /// `recall_patient(entry_id)`
  Future<void> recall(int entryId);

  /// `skip_patient(entry_id)`
  Future<void> skip(int entryId);

  /// `start_service(entry_id)`
  Future<void> startService(int entryId);

  /// `complete_step(entry_id)`: the patient moves on to the next station of their route, or the visit ends.
  Future<void> completeStep(int entryId);

  /// `reopen_step(entry_id, reason)`: undoes a step completed by mistake. The number waits at this
  /// station again, in its old place. Refused once the next station has called the patient.
  Future<void> reopen(int entryId, {required String reason});

  /// `requeue_patient(entry_id, true, reason)`: undoes a skip, back in the original place.
  Future<void> putBack(int entryId, {required String reason});

  /// `transfer_patient(entry_id, to_station_id, reason)`: same queue number, correct station.
  Future<void> transfer(int entryId, String toStationId, {required String reason});

  /// Opens a `station_pauses` row; a database trigger marks the station paused. With [moveTo],
  /// also `move_waiting_patients(from, to, reason)` (front desk and admin only). Returns how many moved.
  Future<int> pause(String stationId, {required String reason, String? moveTo});

  /// Closes the open `station_pauses` row of the station.
  Future<void> resume(String stationId);
}
