import '../../../data/models/my_queue.dart';

/// The words on a patient's ticket, the same on Home and on My queue.
extension MyQueueWords on MyQueueCard {
  /// What to do now.
  String get headline => switch (stage) {
    QueueStage.booked => 'Check in at the front desk',
    QueueStage.inService => 'Being served at $stationName',
    QueueStage.skipped => 'See the staff at $stationName',
    QueueStage.completed => 'Visit completed',
    _ => 'Go to $stationName',
  };

  /// Where that is in the visit.
  String? get subline {
    final n = stops.length;
    return switch (stage) {
      QueueStage.booked => stationName == null ? null : 'Then go to $stationName',
      QueueStage.completed => n == 0 ? null : 'All $n stations done',
      _ => n == 0 || stepNumber == 0 ? null : 'Station $stepNumber of $n',
    };
  }
}
