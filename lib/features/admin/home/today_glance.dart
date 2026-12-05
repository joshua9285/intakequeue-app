import '../../../data/models/patient_portal.dart' show BookingCatalog;
import '../../../data/repositories/admin_repository.dart';

/// What is happening at the RHU right now, for the top of Admin home. Only counts and minutes:
/// no patient name or record is read (the queue rows hold numbers and times).
class TodayGlance {
  const TodayGlance({
    required this.waiting,
    required this.beingServed,
    required this.finished,
    required this.arrived,
    this.longestWaitMinutes,
    this.pausedStations = const [],
  });

  /// Patients in the line, not called yet. A patient who waits at two stations is counted at each.
  final int waiting;

  /// Patients called, or already with the health worker.
  final int beingServed;

  /// Visits that were completed today, and all visits that began today (not cancelled).
  final int finished, arrived;

  /// How long the one who has waited longest has been in the line, or null when nobody waits.
  final int? longestWaitMinutes;

  /// Names of the stations that are paused (lunch, power cut, no staff).
  final List<String> pausedStations;

  /// Works the figures out from rows read today. [now] is a moment (UTC or not): the Philippine day is taken from it.
  static TodayGlance of({
    required List<DbRow> queue,
    required List<DbRow> visits,
    required List<DbRow> stations,
    required DateTime now,
  }) {
    final waitingRows = queue.where((q) => q['status'] == 'waiting');
    final waits = [
      for (final q in waitingRows)
        if (DateTime.tryParse('${q['original_queued_at'] ?? ''}') case final since?)
          // A clock that is a little behind must not give a negative wait.
          now.difference(since).inMinutes.clamp(0, 1 << 30),
    ];
    return TodayGlance(
      waiting: waitingRows.length,
      beingServed: queue.where((q) => q['status'] == 'called' || q['status'] == 'in_service').length,
      finished: visits.where((v) => v['status'] == 'completed').length,
      arrived: visits.where((v) => v['status'] != 'cancelled').length,
      longestWaitMinutes: waits.isEmpty ? null : waits.reduce((a, b) => a > b ? a : b),
      pausedStations: [
        for (final s in stations)
          if (s['is_paused'] == true && s['is_active'] != false) '${s['name']}',
      ],
    );
  }
}

/// The Philippine day of [now] as YYYY-MM-DD, and the day after it.
(String, String) rhuDayKeys(DateTime now) {
  final ph = now.toUtc().add(const Duration(hours: 8));
  final day = DateTime.utc(ph.year, ph.month, ph.day);
  return (BookingCatalog.dateKey(day), BookingCatalog.dateKey(day.add(const Duration(days: 1))));
}

/// Reads today's queue, visits and paused stations and works the figures out. Three small reads.
Future<TodayGlance> loadTodayGlance(AdminSource source, {DateTime? now}) async {
  final at = (now ?? DateTime.now()).toUtc();
  final (today, tomorrow) = rhuDayKeys(at);
  final (queue, visits, stations) = await (
    source.rows(
      'queue_entries',
      oneOf: ('status', const ['waiting', 'called', 'in_service']),
      between: ('original_queued_at', '${today}T00:00:00+08:00', '${tomorrow}T00:00:00+08:00'),
    ),
    source.rows('visits', equals: {'visit_date': today}),
    source.rows('stations', equals: {'is_paused': true}),
  ).wait;
  return TodayGlance.of(queue: queue, visits: visits, stations: stations, now: at);
}
