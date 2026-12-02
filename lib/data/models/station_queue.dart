/// What the staff station-queue screen shows (Fig. 10, 11).
///
/// Two ideas stay separate, as at RHU Luisiana:
/// - a **station** is where the patient waits (Vital Signs, PhilHealth, Consultation, Pharmacy);
/// - a **service** is the program the patient came for (Prenatal, Dental, Immunization ...).
/// One queue number follows the patient through every station of their service's route.
library;

/// One station, in RHU order.
class QueueStation {
  const QueueStation({
    required this.stationId,
    required this.name,
    required this.stepOrder,
    this.isPaused = false,
    this.waitingCount = 0,
    this.nowServing,
  });

  final String stationId;
  final String name;
  final int stepOrder;
  final bool isPaused;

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

  /// The patient being called or served. At most one per station in the sample; with several
  /// servers the first called one comes first.
  QueueEntry? get current {
    final active = entries.where((e) => e.isActive).toList();
    return active.isEmpty ? null : active.first;
  }

  /// Waiting patients in call order: priority lane first, then place in line.
  List<QueueEntry> get waiting => entries.where((e) => e.status == 'waiting').toList();

  List<QueueEntry> get skipped => entries.where((e) => e.status == 'skipped').toList();
}

/// A failed action with words the staff member can read ("This station is paused").
class QueueActionException implements Exception {
  const QueueActionException(this.message);

  final String message;

  @override
  String toString() => message;
}
