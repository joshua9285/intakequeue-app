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

  static double? _minutes(Object? from, Object? to) {
    final a = DateTime.tryParse('${from ?? ''}'), b = DateTime.tryParse('${to ?? ''}');
    return a == null || b == null ? null : b.difference(a).inSeconds / 60;
  }

  /// Supabase returns at most 1000 rows at a time.
  static Future<List<Map<String, dynamic>>> _all(
    PostgrestTransformBuilder<PostgrestList> Function(int from, int to) page,
  ) async {
    final out = <Map<String, dynamic>>[];
    while (true) {
      final rows = await page(out.length, out.length + 999);
      out.addAll(rows);
      if (rows.length < 1000) return out;
    }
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
    return loaded.isEmpty ? const [SampleReportsSource.builtIn] : loaded;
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

  @override
  Future<List<VisitRecord>> visits(DateTime from, DateTime to, ReportData data) => _pilot(from, to);

  Future<List<VisitRecord>> _pilot(DateTime from, DateTime to) async {
    final rows = await _all(
      (a, b) => _client
          .from('visits')
          .select(
            'visit_date, visit_source, status, is_emergency, outage_id, arrived_at, completed_at, reopened_at, '
            'initial_service_id, service:services!initial_service_id(name), '
            'queue_entries(station_id, status, original_queued_at, called_at, service_started_at, completed_at)',
          )
          .gte('visit_date', _day(from))
          .lte('visit_date', _day(to))
          .neq('status', 'cancelled')
          .order('id', ascending: true)
          .range(a, b),
    );
    return [
      for (final r in rows)
        VisitRecord(
          date: DateTime.parse(r['visit_date'] as String),
          serviceId: r['initial_service_id'] as String,
          serviceName: (r['service']?['name'] as String?) ?? r['initial_service_id'] as String,
          isBooked: r['visit_source'] != 'walk_in',
          status: r['status'] as String,
          isEmergency: r['is_emergency'] == true,
          isOutage: r['outage_id'] != null,
          arrivedAt: _time(r['arrived_at']),
          totalMin: r['status'] == 'completed' && r['reopened_at'] == null
              ? _minutes(r['arrived_at'], r['completed_at'])
              : null,
          steps: [
            for (final q in r['queue_entries'] as List)
              StepRecord(
                stationId: q['station_id'] as String,
                status: q['status'] as String,
                waitMin: _minutes(q['original_queued_at'], q['called_at']),
                serviceMin: _minutes(q['service_started_at'], q['completed_at']),
              ),
          ],
        ),
    ];
  }

  @override
  Future<DashboardFigures> simulatedFigures(
    DateTime from,
    DateTime to,
    ReportData data,
    List<StationInfo> stations, {
    String? service,
    String? station,
  }) async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'simulated_dashboard',
      params: {
        'p_dataset': data.id,
        'p_from': _day(from),
        'p_to': _day(to),
        'p_service': service,
        'p_station': station,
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
    return _client
        .from('appointments')
        .count()
        .eq('status', 'no_show')
        .gte('appointment_date', _day(from))
        .lte('appointment_date', _day(to));
  }

  @override
  Future<List<BarangayCount>> barangayCounts(DateTime from, DateTime to, ReportData data) async {
    final names = await _barangayNames();
    if (data.isSimulated) {
      final rows = await _client.rpc<List<dynamic>>(
        'simulated_barangay_counts',
        params: {'p_dataset': data.id, 'p_from': _day(from), 'p_to': _day(to)},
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
      params: {'p_from': _day(from), 'p_to': _day(to)},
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

  @override
  Future<List<WeeklyCount>> weeklyCounts(ReportData data) async {
    if (data == SampleReportsSource.builtIn) return const SampleReportsSource().weeklyCounts(data);
    final names = await _barangayNames();
    final categories = {
      for (final r in await _client.from('ref_morbidity_fhsis42').select('morbidity_id, disease_condition'))
        r['morbidity_id'] as String: r['disease_condition'] as String,
    };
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
  Future<void> logExport(String reportType, {DateTime? from, DateTime? to, required bool simulated}) =>
      _client.from('report_exports').insert({
        'report_type': reportType,
        'file_format': 'csv',
        'date_from': from == null ? null : _day(from),
        'date_to': to == null ? null : _day(to),
        'is_simulated': simulated,
      });
}
