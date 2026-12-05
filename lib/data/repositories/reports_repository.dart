import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/reports.dart';
import 'reports_source.dart';
import 'sample_reports_source.dart';

/// The real reports (Fig. 18, 19), from Supabase under row level security. Never reads a patient's name.
class SupabaseReportsSource implements ReportsSource {
  SupabaseReportsSource(this._client);

  final SupabaseClient _client;

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  /// A database time as Philippine clock time, whatever the device is set to.
  static DateTime? _time(Object? v) {
    final t = DateTime.tryParse('${v ?? ''}');
    if (t == null) return null;
    final p = t.toUtc().add(const Duration(hours: 8));
    return DateTime(p.year, p.month, p.day, p.hour, p.minute, p.second);
  }

  Future<List<ReportData>> _datasets(String kind) async {
    final rows = await _client
        .from('simulated_datasets')
        .select('id, name')
        .eq('kind', kind)
        .eq('is_active', true)
        .order('id', ascending: true);
    return [for (final r in rows) ReportData((r['id'] as num).toInt(), r['name'] as String)];
  }

  @override
  Future<List<ReportData>> visitData() async => [ReportData.pilot, ...await _datasets('visits')];

  @override
  Future<List<ReportData>> weeklyData() async {
    final loaded = await _datasets('weekly_counts');
    // The pilot records first: once the RHU has entered diagnosis categories, the trends come from them.
    return [
      ReportData.pilot,
      ...(loaded.isEmpty ? const [SampleReportsSource.builtIn] : loaded),
    ];
  }

  @override
  Future<List<StationInfo>> stations() async {
    final rows = await _client
        .from('stations')
        .select('station_id, name')
        .eq('is_active', true)
        .order('step_order', ascending: true);
    return [for (final r in rows) StationInfo(r['station_id'] as String, r['name'] as String)];
  }

  /// psgc10 -> the name the RHU uses, which is also the name on the map.
  Future<Map<String, String>> _barangayNames() async {
    final rows = await _client.from('ref_barangay').select('psgc10, rhu_label');
    return {for (final r in rows) r['psgc10'] as String: r['rhu_label'] as String};
  }

  /// The same totals for every staff member: the database sends when and where, never who.
  @override
  Future<List<VisitRecord>> visits(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  }) async {
    final rows = await _client.rpc<List<dynamic>>(
      'report_visits',
      params: {'p_from': _day(from), 'p_to': _day(to), ...who.params},
    );
    return [for (final r in rows) visitFromRow(r as Map<String, dynamic>)];
  }

  static double? _minutes(Object? v) => (v as num?)?.toDouble();

  /// One visit as `report_visits` sends it. The minutes are already worked out.
  static VisitRecord visitFromRow(Map<String, dynamic> r) => VisitRecord(
    date: DateTime.parse(r['date'] as String),
    serviceId: r['service_id'] as String,
    serviceName: r['service'] as String,
    isBooked: r['booked'] == true,
    status: r['status'] as String,
    isEmergency: r['emergency'] == true,
    isOutage: r['outage'] == true,
    arrivedAt: _time(r['arrived_at']),
    totalMin: _minutes(r['total']),
    steps: [
      for (final q in r['steps'] as List)
        StepRecord(
          stationId: q['station'] as String,
          status: q['status'] as String,
          waitMin: _minutes(q['wait']),
          serviceMin: _minutes(q['service']),
        ),
    ],
  );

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
    final json = await _client.rpc<Map<String, dynamic>>(
      'simulated_dashboard',
      params: {
        'p_dataset': data.id,
        'p_from': _day(from),
        'p_to': _day(to),
        'p_service': service,
        'p_station': station,
        ...who.params,
      },
    );
    return SimulatedFigures(json, stations, from, to);
  }

  @override
  Future<List<MonthCount>> months(ReportData data) async {
    if (!data.isSimulated) return const [];
    final rows = await _client.rpc<List<dynamic>>('simulated_months', params: {'p_dataset': data.id});
    return [
      for (final r in rows)
        MonthCount(r[0] as int, r[1] as int, r[2] as String, r[3] as int, DateTime.parse(r[4] as String)),
    ];
  }

  @override
  Future<List<(DateTime, int)>> dailyCases(ReportData data, {required String category, String? barangay}) async {
    if (data == SampleReportsSource.builtIn) return const [];
    final rows = await _client.rpc<List<dynamic>>(
      'simulated_daily_cases',
      params: {'p_dataset': data.id, 'p_category': category, 'p_barangay': barangay},
    );
    return [for (final r in rows) (DateTime.parse(r[0] as String), r[1] as int)];
  }

  @override
  Future<int?> noShows(DateTime from, DateTime to, ReportData data) async {
    if (data.isSimulated) return null;
    return _client.rpc<int>('report_no_shows', params: {'p_from': _day(from), 'p_to': _day(to)});
  }

  @override
  Future<OutageSummary?> outages(DateTime from, DateTime to, ReportData data) async {
    if (data.isSimulated) return null;
    // Philippine days, as everywhere else in the reports.
    final rows = await _client
        .from('system_outages')
        .select('started_at, ended_at')
        .gte('started_at', '${_day(from)}T00:00:00+08:00')
        .lt('started_at', '${_day(to.add(const Duration(days: 1)))}T00:00:00+08:00');
    final now = DateTime.now().toUtc();
    var minutes = 0;
    var open = false;
    for (final r in rows) {
      final start = DateTime.parse(r['started_at'] as String);
      final end = r['ended_at'] == null ? null : DateTime.parse(r['ended_at'] as String);
      open = open || end == null;
      minutes += (end ?? now).difference(start).inMinutes;
    }
    return OutageSummary(count: rows.length, minutes: minutes, stillOpen: open);
  }

  @override
  Future<List<BarangayCount>> barangayCounts(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  }) async {
    final names = await _barangayNames();
    if (data.isSimulated) {
      final rows = await _client.rpc<List<dynamic>>(
        'simulated_barangay_counts',
        params: {'p_dataset': data.id, 'p_from': _day(from), 'p_to': _day(to), ...who.params},
      );
      return [for (final r in rows) BarangayCount(names[r[0]] ?? unknownBarangay, r[1] as String, r[2] as int)];
    }
    final services = {
      for (final s in await _client.from('services').select('service_id, name'))
        s['service_id'] as String: s['name'] as String,
    };
    // The database hides counts that are too small (system_settings.small_count_threshold).
    final rows = await _client.rpc<List<dynamic>>(
      'barangay_service_counts',
      params: {'p_from': _day(from), 'p_to': _day(to), ...who.params},
    );
    return [
      for (final r in rows)
        BarangayCount(
          names[r['barangay_psgc10']] ?? unknownBarangay,
          services[r['service_id']] ?? '${r['service_id']}',
          (r['patients'] as num?)?.toInt(),
        ),
    ];
  }

  Future<Map<String, String>> _categoryNames() async => {
    for (final r in await _client.from('ref_morbidity_fhsis42').select('morbidity_id, disease_condition'))
      r['morbidity_id'] as String: r['disease_condition'] as String,
  };

  @override
  Future<List<DiagnosisCount>> diagnosisCounts(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  }) async {
    final categories = await _categoryNames();
    String name(Object? id) => categories[id] ?? '$id';
    if (data.isSimulated) {
      final rows = await _client.rpc<List<dynamic>>(
        'simulated_diagnosis_counts',
        params: {'p_dataset': data.id, 'p_from': _day(from), 'p_to': _day(to), ...who.params},
      );
      return [for (final r in rows) DiagnosisCount(name(r[0]), r[1] as String, r[2] as String, (r[3] as num).toInt())];
    }
    final rows = await _client.rpc<List<dynamic>>(
      'diagnosis_counts',
      params: {'p_from': _day(from), 'p_to': _day(to), ...who.params},
    );
    return [
      for (final r in rows)
        DiagnosisCount(name(r['morbidity_id']), r['sex'] as String, '${r['age_group']}', (r['cases'] as num?)?.toInt()),
    ];
  }

  @override
  Future<DataQuality?> dataQuality(DateTime from, DateTime to, ReportData data) async {
    if (data.isSimulated) return null;
    final json = await _client.rpc<Map<String, dynamic>?>(
      'report_data_quality',
      params: {'p_from': _day(from), 'p_to': _day(to)},
    );
    return json == null ? null : DataQuality.fromJson(json);
  }

  @override
  Future<List<WeeklyCount>> weeklyCounts(ReportData data) async {
    if (data == SampleReportsSource.builtIn) return const SampleReportsSource().weeklyCounts(data);
    final names = await _barangayNames();
    final categories = {
      for (final r in await _client.from('ref_morbidity_fhsis42').select('morbidity_id, disease_condition'))
        r['morbidity_id'] as String: r['disease_condition'] as String,
    };
    if (!data.isSimulated) {
      // Staff-entered primary diagnosis categories. Weekly counts below the privacy limit come back hidden.
      final rows = await _client.rpc<List<dynamic>>(
        'weekly_case_counts',
        params: {'p_from': '2020-01-01', 'p_to': _day(DateTime.now())},
      );
      return [
        for (final r in rows)
          if (DateTime.tryParse('${r['week_start']}') case final monday?)
            WeeklyCount(
              names[r['barangay_psgc10']] ?? unknownBarangay,
              categories[r['morbidity_id']] ?? '${r['morbidity_id']}',
              isoWeekOf(monday).$1,
              isoWeekOf(monday).$2,
              (r['cases'] as num?)?.toInt() ?? 0,
              hidden: r['is_suppressed'] == true,
            ),
      ];
    }
    // One answer with every row: thousands of them, so no pages of 1000.
    final rows = await _client.rpc<List<dynamic>>('simulated_weekly', params: {'p_dataset': data.id});
    return [
      for (final r in rows)
        WeeklyCount(
          names[r[0]] ?? unknownBarangay,
          categories[r[1]] ?? '${r[1]}',
          r[2] as int,
          r[3] as int,
          r[4] as int,
        ),
    ];
  }

  @override
  Future<List<TrendReview>> trendReviews(ReportData data, {required String category, String? barangay}) async {
    if (data == SampleReportsSource.builtIn) {
      return const SampleReportsSource().trendReviews(data, category: category, barangay: barangay);
    }
    var q = _client
        .from('prediction_reviews')
        .select('reviewed_at, note, method, possible_increase')
        .eq('category', category);
    // The pilot records have no dataset.
    q = data.id == null ? q.isFilter('dataset_id', null) : q.eq('dataset_id', data.id!);
    q = barangay == null ? q.isFilter('barangay', null) : q.eq('barangay', barangay);
    final rows = await q.order('reviewed_at', ascending: false).limit(20);
    return [
      for (final r in rows)
        TrendReview(
          reviewedAt: _time(r['reviewed_at'])!,
          note: r['note'] as String,
          method: r['method'] as String,
          possibleIncrease: r['possible_increase'] as bool,
        ),
    ];
  }

  @override
  Future<void> addTrendReview(
    ReportData data, {
    required String category,
    String? barangay,
    required String method,
    required bool possibleIncrease,
    required String note,
  }) {
    if (data == SampleReportsSource.builtIn) {
      return const SampleReportsSource().addTrendReview(
        data,
        category: category,
        barangay: barangay,
        method: method,
        possibleIncrease: possibleIncrease,
        note: note,
      );
    }
    return _client.from('prediction_reviews').insert({
      'dataset_id': data.id,
      'barangay': barangay,
      'category': category,
      'method': method,
      'possible_increase': possibleIncrease,
      'note': note.trim(),
    });
  }

  @override
  Future<void> logExport(
    String reportType, {
    DateTime? from,
    DateTime? to,
    required bool simulated,
    String format = 'csv',
    Map<String, Object?> filters = const {},
  }) => _client.from('report_exports').insert({
    'report_type': reportType,
    'file_format': format,
    'filters': filters,
    'date_from': from == null ? null : _day(from),
    'date_to': to == null ? null : _day(to),
    'is_simulated': simulated,
  });
}
