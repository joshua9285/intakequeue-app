/// Where a report takes its numbers: the pilot records, or one simulated dataset. Never both.
class ReportData {
  const ReportData(this.id, this.name);

  /// Null is the pilot records.
  final int? id;
  final String name;

  bool get isSimulated => id != null;

  static const pilot = ReportData(null, 'Pilot records');

  @override
  bool operator ==(Object other) => other is ReportData && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// One station step of a visit.
class StepRecord {
  const StepRecord({required this.stationId, required this.status, this.waitMin, this.serviceMin});

  final String stationId, status;

  /// Queued to called.
  final double? waitMin;

  /// Service started to completed.
  final double? serviceMin;
}

/// One visit without any name: only what the reports count. Times are Philippine time.
class VisitRecord {
  const VisitRecord({
    required this.date,
    required this.serviceId,
    required this.serviceName,
    required this.isBooked,
    required this.status,
    required this.steps,
    this.arrivedAt,
    this.totalMin,
    this.isEmergency = false,
    this.isOutage = false,
  });

  final DateTime date;
  final String serviceId, serviceName, status;
  final bool isBooked, isEmergency, isOutage;
  final List<StepRecord> steps;
  final DateTime? arrivedAt;

  /// Arrival to completed.
  final double? totalMin;

  /// Emergencies and visits typed in after an outage are counted, but not timed (flowchart).
  bool get isTimed => !isEmergency && !isOutage;
}

class StationInfo {
  const StationInfo(this.id, this.name);
  final String id, name;
}

double? averageOf(Iterable<double?> values) {
  var sum = 0.0, n = 0;
  for (final v in values) {
    if (v == null) continue;
    sum += v;
    n++;
  }
  return n == 0 ? null : sum / n;
}

/// The figures of one station for a period. Null means no record, which is not the same as zero.
class StationFigures {
  StationFigures(this.station, Iterable<VisitRecord> visits) {
    bool here(StepRecord s) => s.stationId == station.id;
    final timed = [for (final v in visits.where((v) => v.isTimed)) ...v.steps.where(here)];
    final all = [for (final v in visits) ...v.steps.where(here)];
    served = all.where((s) => s.status == 'completed').length;
    wait = averageOf(timed.map((s) => s.waitMin));
    service = averageOf(timed.map((s) => s.serviceMin));
    waitingNow = all.where((s) => s.status == 'waiting').length;
    unserved = all.where((s) => s.status == 'skipped' || s.status == 'not_served').length;
  }

  final StationInfo station;
  late final int served, waitingNow, unserved;
  late final double? wait, service;
}

/// Everything the dashboard shows, worked out from the visits of the chosen period and service.
class DashboardFigures {
  DashboardFigures(this.visits, List<StationInfo> stations, this.from, this.to)
    : stations = [for (final s in stations) StationFigures(s, visits)];

  final List<VisitRecord> visits;
  final List<StationFigures> stations;
  final DateTime from, to;

  int get patients => visits.length;
  int get booked => visits.where((v) => v.isBooked).length;
  int get walkIns => patients - booked;
  int count(String status) => visits.where((v) => v.status == status).length;
  int get emergencies => visits.where((v) => v.isEmergency).length;
  int get outage => visits.where((v) => v.isOutage).length;
  int get unservedSteps => stations.fold(0, (n, s) => n + s.unserved);

  /// Arrival to completed, of finished visits.
  double? get averageTotal => averageOf(visits.where((v) => v.isTimed).map((v) => v.totalMin));

  /// Queued to called, over every station step.
  double? get averageWait =>
      averageOf([for (final v in visits.where((v) => v.isTimed)) ...v.steps.map((s) => s.waitMin)]);

  /// Visits of each day, with every day of the period present.
  late final List<(DateTime, int)> byDay = () {
    final counts = <DateTime, int>{};
    for (final v in visits) {
      counts[v.date] = (counts[v.date] ?? 0) + 1;
    }
    return [for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) (d, counts[d] ?? 0)];
  }();

  /// Arrivals in each hour from 7 AM to 4 PM, wider when someone arrived outside it.
  late final List<(int, int)> byHour = () {
    final counts = <int, int>{};
    for (final v in visits) {
      final h = v.arrivedAt?.hour;
      if (h != null) counts[h] = (counts[h] ?? 0) + 1;
    }
    var first = 7, last = 16;
    for (final h in counts.keys) {
      if (h < first) first = h;
      if (h > last) last = h;
    }
    return [for (var h = first; h <= last; h++) (h, counts[h] ?? 0)];
  }();

  late final List<(String, int)> byService = () {
    final counts = <String, int>{};
    for (final v in visits) {
      counts[v.serviceName] = (counts[v.serviceName] ?? 0) + 1;
    }
    return [for (final e in counts.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
  }();
}

/// Patients of one barangay who availed one service. [patients] is null when the count is too small to show.
class BarangayCount {
  const BarangayCount(this.barangay, this.service, this.patients);
  final String barangay, service;
  final int? patients;
}

const outsideLuisiana = 'Outside Luisiana';
const unknownBarangay = 'Unknown barangay';

/// Sum of one barangay over the services kept by the filter.
class BarangayTotal {
  const BarangayTotal({this.patients = 0, this.hidden = false});

  final int patients;

  /// True when at least one count was too small to show, so [patients] leaves it out.
  final bool hidden;

  bool get isEmpty => patients == 0 && !hidden;

  /// "12", "12+" when a small count is left out, "few" when all of them are.
  String get label => !hidden ? '$patients' : (patients == 0 ? 'few' : '$patients+');

  static Map<String, BarangayTotal> of(Iterable<BarangayCount> counts) {
    final out = <String, BarangayTotal>{};
    for (final c in counts) {
      final t = out[c.barangay] ?? const BarangayTotal();
      out[c.barangay] = BarangayTotal(patients: t.patients + (c.patients ?? 0), hidden: t.hidden || c.patients == null);
    }
    return out;
  }
}

/// SIMULATED cases of one diagnosis category in one barangay in one week.
class WeeklyCount {
  const WeeklyCount(this.barangay, this.category, this.year, this.week, this.cases);
  final String barangay, category;
  final int year, week, cases;
}

class WeekPoint {
  const WeekPoint(this.year, this.week, this.cases);
  final int year, week, cases;
}

/// Weekly totals of the chosen barangay (null for all) and category.
/// A week of the dataset without a row for them counts as zero cases.
List<WeekPoint> weeklySeries(List<WeeklyCount> rows, {String? barangay, required String category}) {
  final weeks = <(int, int), int>{};
  for (final r in rows) {
    final key = (r.year, r.week);
    weeks.putIfAbsent(key, () => 0);
    if (r.category == category && (barangay == null || r.barangay == barangay)) weeks[key] = weeks[key]! + r.cases;
  }
  final keys = weeks.keys.toList()..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final k in keys) WeekPoint(k.$1, k.$2, weeks[k]!)];
}
