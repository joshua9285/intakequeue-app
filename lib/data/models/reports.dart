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

/// Age bands of the reports: the age on the day of the visit. The same five bands as the simulated datasets.
enum AgeGroup {
  baby('0-4', '0 to 4 years'),
  child('5-9', '5 to 9 years'),
  adolescent('10-19', '10 to 19 years'),
  adult('20-59', '20 to 59 years'),
  senior('60+', '60 years and over');

  const AgeGroup(this.code, this.label);

  /// The word the database uses.
  final String code;
  final String label;
}

enum PatientSex {
  female('F', 'Female'),
  male('M', 'Male');

  const PatientSex(this.code, this.label);
  final String code;
  final String label;
}

/// Which patients a report counts: everyone, or one sex and/or one age group. The database applies it
/// before counting, so a small count stays hidden after filtering and no screen ever receives an age or a sex.
class ReportWho {
  const ReportWho({this.sex, this.ageGroup});

  final PatientSex? sex;
  final AgeGroup? ageGroup;

  static const everyone = ReportWho();

  bool get isEveryone => sex == null && ageGroup == null;

  /// "Everyone", "Female", "60 years and over" or "Female, 60 years and over".
  String get label => isEveryone ? 'Everyone' : [?sex?.label, ?ageGroup?.label].join(', ');

  /// The arguments of the database functions, only for what is chosen.
  Map<String, Object> get params => {'p_sex': ?sex?.code, 'p_age_group': ?ageGroup?.code};

  /// For the export log.
  Map<String, Object?> get logged => {'sex': sex?.code, 'age_group': ageGroup?.code};

  ReportWho copyWith({Object? sex = _keep, Object? ageGroup = _keep}) => ReportWho(
    sex: identical(sex, _keep) ? this.sex : sex as PatientSex?,
    ageGroup: identical(ageGroup, _keep) ? this.ageGroup : ageGroup as AgeGroup?,
  );

  static const _keep = Object();

  @override
  bool operator ==(Object other) => other is ReportWho && other.sex == sex && other.ageGroup == ageGroup;
  @override
  int get hashCode => Object.hash(sex, ageGroup);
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

  /// Already added up by the database.
  StationFigures.counted(this.station, {required this.served, this.wait, this.service}) : waitingNow = 0, unserved = 0;

  final StationInfo station;
  late final int served, waitingNow, unserved;
  late final double? wait, service;
}

/// Everything the dashboard shows, worked out from the visits of the chosen period and service.
class DashboardFigures {
  DashboardFigures(this.visits, List<StationInfo> stations, this.from, this.to)
    : _stationFigures = [for (final s in stations) StationFigures(s, visits)];

  final List<VisitRecord> visits;
  final List<StationFigures> _stationFigures;
  List<StationFigures> get stations => _stationFigures;
  final DateTime from, to;

  int get patients => visits.length;
  int get booked => visits.where((v) => v.isBooked).length;
  int get walkIns => patients - booked;
  int count(String status) => visits.where((v) => v.status == status).length;
  int get emergencies => visits.where((v) => v.isEmergency).length;
  int get outage => visits.where((v) => v.isOutage).length;
  int get unservedSteps => stations.fold(0, (n, s) => n + s.unserved);

  /// Patients on each day of the week (Monday first), with the average on the days that had patients.
  /// A day with no patients (a Sunday, a holiday) is left out of the average, so it does not drag it down.
  List<WeekdayFigure> get byWeekday {
    final totals = List.filled(7, 0), days = List.filled(7, 0);
    for (final (d, n) in byDay) {
      totals[d.weekday - 1] += n;
      if (n > 0) days[d.weekday - 1]++;
    }
    return [
      for (var i = 0; i < 7; i++)
        WeekdayFigure(weekdayNames[i], totals[i], days[i] == 0 ? null : totals[i] / days[i]),
    ];
  }

  /// Finished visits that took at most [minutes] from arrival to completed, and all finished visits with a time.
  /// Emergencies and visits typed in after an outage have no time that counts. A simulated dataset comes already
  /// added up, so it has no visits to count and this is (0, 0).
  (int, int) withinTarget(int minutes) {
    final timed = [for (final v in visits) if (v.isTimed && v.totalMin != null) v.totalMin!];
    return (timed.where((m) => m <= minutes).length, timed.length);
  }

  /// Arrival to completed, of finished visits.
  double? get averageTotal => averageOf(visits.where((v) => v.isTimed).map((v) => v.totalMin));

  /// Queued to called, over every station step.
  double? get averageWait =>
      averageOf([for (final v in visits.where((v) => v.isTimed)) ...v.steps.map((s) => s.waitMin)]);

  /// Visits of each day, with every day of the period present.
  List<(DateTime, int)> get byDay => _byDay;
  late final List<(DateTime, int)> _byDay = () {
    final counts = <DateTime, int>{};
    for (final v in visits) {
      counts[v.date] = (counts[v.date] ?? 0) + 1;
    }
    return [for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) (d, counts[d] ?? 0)];
  }();

  /// Arrivals in each hour from 7 AM to 4 PM, wider when someone arrived outside it.
  List<(int, int)> get byHour => _byHour;
  late final List<(int, int)> _byHour = () {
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

  /// Choices of the service filter: id and name.
  List<(String, String)> get services => _services;
  late final List<(String, String)> _services = {
    for (final v in visits) v.serviceId: v.serviceName,
  }.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => a.$2.compareTo(b.$2));

  List<(String, int)> get byService => _byService;
  late final List<(String, int)> _byService = () {
    final counts = <String, int>{};
    for (final v in visits) {
      counts[v.serviceName] = (counts[v.serviceName] ?? 0) + 1;
    }
    return [for (final e in counts.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
  }();
}

/// Figures of simulated visits, already added up by the database (`simulated_dashboard`).
class SimulatedFigures extends DashboardFigures {
  SimulatedFigures(this._json, this._stations, DateTime from, DateTime to) : super(const [], const [], from, to);

  final Map<String, dynamic> _json;
  final List<StationInfo> _stations;

  static double? _number(Object? v) => (v as num?)?.toDouble();
  List<List<dynamic>> _rows(String key) => [for (final r in _json[key] as List) r as List<dynamic>];

  @override
  int get patients => _json['patients'] as int;
  @override
  int get booked => _json['booked'] as int;
  @override
  double? get averageTotal => _number(_json['total']);
  @override
  double? get averageWait => _number(_json['wait']);

  @override
  List<StationFigures> get stations => _counted;
  late final List<StationFigures> _counted = [
    for (final s in _stations)
      if (_rows('stations').where((r) => r[0] == s.id).firstOrNull case final r?)
        StationFigures.counted(s, served: r[1] as int, wait: _number(r[2]), service: _number(r[3]))
      else
        StationFigures.counted(s, served: 0),
  ];

  /// From the first to the last day with a visit, every day between present.
  @override
  List<(DateTime, int)> get byDay => _byDayRows;
  late final List<(DateTime, int)> _byDayRows = () {
    final counts = {for (final r in _rows('days')) DateTime.parse(r[0] as String): r[1] as int};
    if (counts.isEmpty) return <(DateTime, int)>[];
    final last = counts.keys.last;
    return [
      for (var d = counts.keys.first; !d.isAfter(last); d = DateTime(d.year, d.month, d.day + 1)) (d, counts[d] ?? 0),
    ];
  }();

  @override
  List<(int, int)> get byHour => _byHourRows;
  late final List<(int, int)> _byHourRows = [for (final r in _rows('hours')) (r[0] as int, r[1] as int)];

  @override
  List<(String, int)> get byService => _byServiceRows;
  late final List<(String, int)> _byServiceRows = [for (final r in _rows('by_service')) (r[0] as String, r[1] as int)];

  @override
  List<(String, String)> get services => _servicesRows;
  late final List<(String, String)> _servicesRows = [
    for (final r in _rows('services')) (r[0] as String, r[1] as String),
  ];
}

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

class WeekdayFigure {
  const WeekdayFigure(this.name, this.patients, this.average);
  final String name;
  final int patients;

  /// Patients on an average day of this name that had patients; null when there was none.
  final double? average;
}

/// Patients of one service in one month. [lastDay] is the last day with a visit.
class MonthCount {
  const MonthCount(this.year, this.month, this.service, this.patients, this.lastDay);
  final int year, month, patients;
  final String service;
  final DateTime lastDay;
}

/// How days are added up in a chart.
enum Grain {
  day('Day'),
  week('Week'),
  month('Month'),
  year('Year');

  const Grain(this.label);
  final String label;

  DateTime startOf(DateTime d) => switch (this) {
    Grain.day => d,
    Grain.week => DateTime(d.year, d.month, d.day - (d.weekday - 1)),
    Grain.month => DateTime(d.year, d.month),
    Grain.year => DateTime(d.year),
  };

  DateTime after(DateTime d) => switch (this) {
    Grain.day => DateTime(d.year, d.month, d.day + 1),
    Grain.week => DateTime(d.year, d.month, d.day + 7),
    Grain.month => DateTime(d.year, d.month + 1),
    Grain.year => DateTime(d.year + 1),
  };

  /// Totals of each day, week, month or year from the first to the last, with empty ones as zero.
  List<(DateTime, int)> total(Iterable<(DateTime, int)> days) {
    final counts = <DateTime, int>{};
    DateTime? first, last;
    for (final (d, n) in days) {
      final k = startOf(d);
      counts[k] = (counts[k] ?? 0) + n;
      if (first == null || k.isBefore(first)) first = k;
      if (last == null || k.isAfter(last)) last = k;
    }
    return [
      if (first != null)
        for (var d = first; !d.isAfter(last!); d = after(d)) (d, counts[d] ?? 0),
    ];
  }
}

/// Monday of an ISO week.
DateTime mondayOf(int year, int week) {
  final jan4 = DateTime(year, 1, 4);
  return DateTime(year, 1, 4 - (jan4.weekday - 1) + (week - 1) * 7);
}

/// The times the system was down and the RHU worked on paper (the outage page of the front desk).
/// [minutes] counts an outage that is still open up to now.
class OutageSummary {
  const OutageSummary({required this.count, required this.minutes, this.stillOpen = false});

  final int count, minutes;
  final bool stillOpen;
}

/// A staff note on one possible trend ("Mark as reviewed"). It never holds a patient name.
class TrendReview {
  const TrendReview({
    required this.reviewedAt,
    required this.note,
    required this.method,
    required this.possibleIncrease,
  });

  /// Philippine time.
  final DateTime reviewedAt;
  final String note, method;
  final bool possibleIncrease;

  static const minNote = 3, maxNote = 500;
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

/// Primary diagnosis category counts of one sex and age group. [cases] is null when the count is below the privacy limit.
class DiagnosisCount {
  const DiagnosisCount(this.category, this.sex, this.ageGroup, this.cases);
  final String category, sex, ageGroup;
  final int? cases;
}

/// A sum of counts of which some may be hidden: "12", "12+" (at least), or "few" when all of them are hidden.
class CountTotal {
  const CountTotal({this.cases = 0, this.hidden = false});

  final int cases;
  final bool hidden;

  bool get isEmpty => cases == 0 && !hidden;
  String get label => !hidden ? '$cases' : (cases == 0 ? 'few' : '$cases+');

  static CountTotal of(Iterable<int?> counts) {
    var sum = 0, hidden = false;
    for (final c in counts) {
      if (c == null) {
        hidden = true;
      } else {
        sum += c;
      }
    }
    return CountTotal(cases: sum, hidden: hidden);
  }
}

/// One diagnosis category with its total and the totals by sex and by age group.
class DiagnosisRow {
  const DiagnosisRow(this.category, this.total, this.bySex, this.byAge);
  final String category;
  final CountTotal total;
  final Map<String, CountTotal> bySex, byAge;
}

/// The rows of the leading diagnoses table: the biggest total first; a category whose counts are all hidden comes last.
List<DiagnosisRow> diagnosisRows(Iterable<DiagnosisCount> counts) {
  final byCategory = <String, List<DiagnosisCount>>{};
  for (final c in counts) {
    (byCategory[c.category] ??= []).add(c);
  }
  CountTotal sum(Iterable<DiagnosisCount> rows) => CountTotal.of(rows.map((r) => r.cases));
  final rows = [
    for (final MapEntry(key: category, value: cells) in byCategory.entries)
      DiagnosisRow(
        category,
        sum(cells),
        {for (final s in PatientSex.values) s.code: sum(cells.where((c) => c.sex == s.code))},
        {for (final a in AgeGroup.values) a.code: sum(cells.where((c) => c.ageGroup == a.code))},
      ),
  ];
  return rows..sort((a, b) {
    final byTotal = b.total.cases.compareTo(a.total.cases);
    return byTotal != 0 ? byTotal : a.category.compareTo(b.category);
  });
}

/// What is missing from the records of a period. The two diagnosis items are null for staff who may not see them.
class DataQuality {
  const DataQuality({
    required this.visits,
    required this.noBarangay,
    required this.stepsMissingTimes,
    this.consultations,
    this.withoutDiagnosis,
  });

  final int visits, noBarangay, stepsMissingTimes;
  final int? consultations, withoutDiagnosis;

  factory DataQuality.fromJson(Map<String, dynamic> j) => DataQuality(
    visits: (j['visits'] as num).toInt(),
    noBarangay: (j['no_barangay'] as num).toInt(),
    stepsMissingTimes: (j['steps_missing_times'] as num).toInt(),
    consultations: (j['consultations'] as num?)?.toInt(),
    withoutDiagnosis: (j['consultations_without_diagnosis'] as num?)?.toInt(),
  );
}

/// Cases of one diagnosis category in one barangay in one ISO week: simulated, or from the pilot records.
/// [hidden] is a pilot count below the privacy limit, which the database does not send; [cases] is then 0.
class WeeklyCount {
  const WeeklyCount(this.barangay, this.category, this.year, this.week, this.cases, {this.hidden = false});
  final String barangay, category;
  final int year, week, cases;
  final bool hidden;
}

/// The ISO year and week number of the week that holds [day].
(int, int) isoWeekOf(DateTime day) {
  final thursday = DateTime.utc(day.year, day.month, day.day + 4 - day.weekday);
  return (thursday.year, thursday.difference(DateTime.utc(thursday.year)).inDays ~/ 7 + 1);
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
