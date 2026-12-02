/// What the staff station-queue screen shows (Fig. 10, 11).
///
/// Two ideas stay separate, as at RHU Luisiana:
/// - a **station** is where the patient waits (Vital Signs, PhilHealth, Consultation, Pharmacy);
/// - a **service** is the program the patient came for (Prenatal, Dental, Immunization ...).
/// One queue number follows the patient through every station of their service's route.
library;

import 'dart:async';

/// One station, in RHU order.
class QueueStation {
  const QueueStation({
    required this.stationId,
    required this.name,
    required this.stepOrder,
    this.servers = 1,
    this.isPaused = false,
    this.pauseReason,
    this.pausedAt,
    this.waitingCount = 0,
    this.nowServing,
  });

  final String stationId;
  final String name;
  final int stepOrder;

  /// How many patients the station serves at once (`stations.servers`).
  final int servers;
  final bool isPaused;

  /// From the open `station_pauses` row, when the station is paused.
  final String? pauseReason;
  final DateTime? pausedAt;

  /// Patients waiting here right now.
  final int waitingCount;

  /// The queue number being called or served, shown on the station picker.
  final String? nowServing;
}

/// A service that passes through a station (from `service_stations`).
class StationService {
  const StationService({required this.serviceId, required this.letter, required this.name});

  final String serviceId;

  /// The letter in the queue number: A-016 is a General Medicine visit.
  final String letter;
  final String name;
}

/// One patient at a station: a row of `queue_entries` with its visit.
class QueueEntry {
  const QueueEntry({
    required this.entryId,
    required this.visitId,
    required this.queueLabel,
    required this.status,
    required this.serviceLetter,
    required this.serviceName,
    this.isPriority = false,
    this.patientName,
    this.ageSex,
    this.waitingSince,
    this.recallCount = 0,
    this.lineAt,
  });

  final int entryId;
  final int visitId;
  final String queueLabel;

  /// Database `queue_status`: waiting, called, in_service or skipped.
  final String status;
  final String serviceLetter;
  final String serviceName;
  final bool isPriority;

  /// Shown to staff only, for checking the patient privately. Never on the public display.
  final String? patientName;
  final String? ageSex;
  final DateTime? waitingSince;
  final int recallCount;

  /// Place in line (`queue_entries.line_at`), used to order the waiting list.
  final DateTime? lineAt;

  bool get isActive => status == 'called' || status == 'in_service';
}

/// One station's queue at one moment.
class StationQueue {
  const StationQueue({required this.station, required this.entries, required this.services, this.recallLimit});

  final QueueStation station;
  final List<QueueEntry> entries;

  /// Services whose route includes this station, so staff see what kind of patients to expect here.
  final List<StationService> services;

  /// `system_settings.recall_limit`; null when the setting is not readable.
  final int? recallLimit;

  /// Every patient being called or served. The database lets two staff call at the same moment,
  /// so this can hold more than [QueueStation.servers]; the screen shows them all.
  List<QueueEntry> get active => entries.where((e) => e.isActive).toList();

  /// The first patient being called or served, if any.
  QueueEntry? get current => active.firstOrNull;

  /// False while the station already serves as many patients as it has [QueueStation.servers].
  bool get hasRoom => active.length < station.servers;

  /// Waiting patients in call order: priority lane first, then place in line.
  List<QueueEntry> get waiting => entries.where((e) => e.status == 'waiting').toList();

  List<QueueEntry> get skipped => entries.where((e) => e.status == 'skipped').toList();
}

/// A failed action with words the staff member can read ("This station is paused").
class QueueActionException implements Exception {
  const QueueActionException(this.message);

  /// Any error that is not already a [QueueActionException], in plain words. Never the raw text.
  factory QueueActionException.unexpected(Object error) {
    if (error is QueueActionException) return error;
    // The browser reports a lost connection as a ClientException ("Failed to fetch").
    final text = '$error';
    if (error is TimeoutException || text.contains('ClientException') || text.contains('Failed to fetch')) {
      return const QueueActionException(offline);
    }
    return const QueueActionException(unknown);
  }

  static const offline = 'Could not reach the server. Check the connection and try again.';
  static const unknown = 'Something went wrong. Try again.';
  static const notAllowed = 'Your account cannot do this at this station. Ask the RHU admin.';
  static const changed = 'Someone else already changed this number. The list is refreshed.';
  static const duplicate = 'That was already saved. The list is refreshed.';

  final String message;

  @override
  String toString() => message;
}
