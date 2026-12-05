import 'dart:math' as math;

import '../../core/luisiana_shapes.dart';
import '../models/reports.dart';
import 'reports_source.dart';

/// Made-up numbers for tests and previews, and the built-in weekly counts shown until a simulated
/// dataset is loaded. Always the same numbers, so screenshots and tests do not change.
class SampleReportsSource implements ReportsSource {
  const SampleReportsSource();

  static const builtIn = ReportData(-1, 'Built-in simulated sample');

  /// The same pseudo-random number from 0 to 1 for the same inputs, on every device.
  static double _noise(int a, int b) {
    final v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  @override
  Future<List<ReportData>> visitData() async => const [ReportData.pilot, builtIn];

  @override
  Future<List<ReportData>> weeklyData() async => const [builtIn];

  @override
  Future<List<StationInfo>> stations() async => const [
    StationInfo('ST1', 'Vital Signs'),
    StationInfo('ST2', 'PhilHealth and Assessment'),
    StationInfo('ST3', 'Consultation'),
    StationInfo('ST4', 'Pharmacy'),
  ];

  /// Service, and the running share of patients who come for it.
  static const _services = [
    ('S01', 'General Medicine / Consultation', 0.5),
    ('S02', 'NCD / Maintenance Meds', 0.68),
    ('S05', 'Prenatal and Postnatal Check-up', 0.8),
    ('S03', 'Immunization of Babies', 0.9),
    ('S14', 'Family Planning', 1.0),
  ];
  static const _wait = [3.0, 6.0, 12.0, 4.0], _service = [3.0, 5.0, 8.0, 2.0];

  static AgeGroup _ageOf(double r) => r < 0.12
      ? AgeGroup.baby
      : r < 0.2
      ? AgeGroup.child
      : r < 0.3
      ? AgeGroup.adolescent
      : r < 0.8
      ? AgeGroup.adult
      : AgeGroup.senior;

  @override
  Future<List<VisitRecord>> visits(DateTime from, DateTime to, ReportData data, {ReportWho who = ReportWho.everyone}) =>
      _visits(from, to, who);

  /// The made-up visits. The counts below use this one, so a test that watches [visits] sees only what a screen asked.
  Future<List<VisitRecord>> _visits(DateTime from, DateTime to, ReportWho who) async {
    final out = <VisitRecord>[];
    for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) {
      if (d.weekday > 5) continue;
      final seed = d.year * 400 + d.month * 31 + d.day;
      final n = 16 + (_noise(seed, 1) * 16).round();
      for (var i = 0; i < n; i++) {
        double r(int k) => _noise(seed + i * 7, k);
        final service = _services.firstWhere((s) => r(2) <= s.$3);
        final pharmacy = r(3) < 0.6;
        final left = r(15) < 0.03;
        // Made-up sex and age, only so that the filter can be tried. They are never sent out.
        if (who.sex != null && who.sex != (r(17) < 0.55 ? PatientSex.female : PatientSex.male)) continue;
        if (who.ageGroup != null && who.ageGroup != _ageOf(r(18))) continue;
        final steps = [
          for (var k = 0; k < 4; k++)
            k == 3 && !pharmacy
                ? const StepRecord(stationId: 'ST4', status: 'not_needed')
                : StepRecord(
                    stationId: 'ST${k + 1}',
                    status: left && k > 1 ? 'not_served' : 'completed',
                    waitMin: left && k > 1 ? null : _wait[k] * (0.4 + 1.2 * r(6 + k)),
                    serviceMin: left && k > 1 ? null : _service[k] * (0.6 + 0.8 * r(10 + k)),
                  ),
        ];
        out.add(
          VisitRecord(
            date: d,
            serviceId: service.$1,
            serviceName: service.$2,
            isBooked: r(14) < 0.3,
            status: left ? 'left' : 'completed',
            isEmergency: r(16) < 0.01,
            arrivedAt: DateTime(d.year, d.month, d.day, 7, 30 + (r(4) * r(5) * 480).round()),
            steps: steps,
            totalMin: left ? null : steps.fold<double>(0, (t, s) => t + (s.waitMin ?? 0) + (s.serviceMin ?? 0)),
          ),
        );
      }
    }
    return out;
  }

  /// At most the last 120 days, so that a long period stays quick.
  @override
  Future<DashboardFigures> simulatedFigures(
    DateTime from,
    DateTime to,
    ReportData data,
    List<StationInfo> stations, {
    String? service,
    String? station,
    ReportWho who = ReportWho.everyone,
  }) async {
    final start = DateTime(to.year, to.month, to.day - 119);
    final first = from.isBefore(start) ? start : from;
    return DashboardFigures(
      [
        for (final v in await visits(first, to, data, who: who))
          if (service == null || v.serviceId == service) v,
      ],
      [
        for (final s in stations)
          if (station == null || s.id == station) s,
      ],
      first,
      to,
    );
  }

  @override
  Future<List<MonthCount>> months(ReportData data) async => [
    if (data.isSimulated)
      for (var y = 2020; y <= 2026; y++)
        for (var m = 1; m <= (y == 2026 ? 11 : 12); m++)
          for (final (i, s) in _services.indexed)
            MonthCount(y, m, s.$2, (60 * (y - 2015) * _noise(y * 12 + m, i)).round(), DateTime(y, m, 27)),
  ];

  @override
  Future<List<(DateTime, int)>> dailyCases(ReportData data, {required String category, String? barangay}) async =>
      const [];

  @override
  Future<int?> noShows(DateTime from, DateTime to, ReportData data) async => data.isSimulated ? null : 3;

  @override
  Future<OutageSummary?> outages(DateTime from, DateTime to, ReportData data) async =>
      data.isSimulated ? null : const OutageSummary(count: 1, minutes: 45);

  @override
  Future<List<BarangayCount>> barangayCounts(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  }) async {
    final n = (await visits(from, to, data, who: who)).length;
    return [
      if (n > 0)
        for (final (s, service) in _services.indexed) ...[
          for (final (i, b) in luisianaBarangays.indexed)
            if ((_noise(i, s) * _noise(i, 3) * n / 24).round() case final count when count > 0)
              BarangayCount(b.name, service.$2, count),
          BarangayCount(outsideLuisiana, service.$2, (n / 90).ceil()),
        ],
    ];
  }

  /// Made-up counts for the sample: every category, sex and age group, from the number of visits of the period.
  /// A few small cells are hidden, as the database would hide them.
  @override
  Future<List<DiagnosisCount>> diagnosisCounts(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  }) async {
    final n = (await _visits(from, to, ReportWho.everyone)).length;
    return [
      if (n > 0)
        for (final (c, category) in _categories.indexed)
          for (final (s, sex) in PatientSex.values.indexed)
            if (who.sex == null || who.sex == sex)
              for (final (a, age) in AgeGroup.values.indexed)
                if (who.ageGroup == null || who.ageGroup == age)
                  if ((n * category.$2 * _noise(c * 10 + s, a + 5) / 14).round() case final count)
                    DiagnosisCount(category.$1, sex.code, age.code, count < 3 ? null : count),
    ];
  }

  @override
  Future<DataQuality?> dataQuality(DateTime from, DateTime to, ReportData data) async {
    if (data.isSimulated) return null;
    final n = (await _visits(from, to, ReportWho.everyone)).length;
    return DataQuality(
      visits: n,
      noBarangay: n ~/ 40,
      stepsMissingTimes: n ~/ 60,
      consultations: n ~/ 2,
      withoutDiagnosis: n ~/ 25,
    );
  }

  /// Category, size, and where its yearly wave starts.
  static const _categories = [
    ('Acute Respiratory Infection (<5 years old)', 1.2, 0.5),
    ('Acute Watery Diarrhea', 0.7, 2.6),
    ('Hypertension', 1.6, 1.6),
    ('Influenza-Like Illness', 1.0, -0.4),
    ('Skin Diseases', 0.6, 4.0),
  ];

  /// How busy a week is for one category across the whole town: most weeks near 1, a few quiet ones, and now
  /// and then a sudden jump (one week in about 25), as real case counts have. Without it the town total is a
  /// smooth wave that any method forecasts almost perfectly.
  static double _townWeek(int w, int c) {
    final jump = _noise(w * 7 + 3, c + 31) > 0.96 ? 1.7 : 1.0;
    return (0.7 + 0.6 * _noise(w, c + 17)) * jump;
  }

  @override
  Future<List<WeeklyCount>> weeklyCounts(ReportData data) async => [
    for (final (c, category) in _categories.indexed)
      for (final (b, barangay) in luisianaBarangays.indexed)
        for (var w = 0; w < 208; w++)
          WeeklyCount(
            barangay.name,
            category.$1,
            2023 + w ~/ 52,
            1 + w % 52,
            // A yearly wave that never drops to nothing (there are always some cases), a slow rise over the
            // years, the town's busy and quiet weeks, and each barangay's own ups and downs.
            (category.$2 *
                    (0.5 + 1.4 * _noise(b, 40)) *
                    (1.3 + 0.8 * math.sin(w * math.pi / 26 + category.$3)) *
                    (1 + 0.04 * w / 52) *
                    _townWeek(w, c) *
                    (0.4 + 1.2 * _noise(b * 53 + w, c)))
                .round(),
          ),
  ];

  /// Kept in memory only, shared by every sample source. A test calls [forgetReviews] to start clean.
  static final _reviews = <(int?, String, String?), List<TrendReview>>{};

  static void forgetReviews() => _reviews.clear();

  @override
  Future<List<TrendReview>> trendReviews(ReportData data, {required String category, String? barangay}) async =>
      List.of(_reviews[(data.id, category, barangay)] ?? const []);

  @override
  Future<void> addTrendReview(
    ReportData data, {
    required String category,
    String? barangay,
    required String method,
    required bool possibleIncrease,
    required String note,
  }) async {
    (_reviews[(data.id, category, barangay)] ??= []).insert(
      0,
      TrendReview(reviewedAt: DateTime.now(), note: note.trim(), method: method, possibleIncrease: possibleIncrease),
    );
  }

  @override
  Future<void> logExport(
    String reportType, {
    DateTime? from,
    DateTime? to,
    required bool simulated,
    String format = 'csv',
    Map<String, Object?> filters = const {},
  }) async {}
}
