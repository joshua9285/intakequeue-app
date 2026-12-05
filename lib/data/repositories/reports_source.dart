import '../models/reports.dart';

/// Where the dashboard, the barangay map and the possible trends get their numbers.
/// `SupabaseReportsSource` is the real one; `SampleReportsSource` works without a database.
abstract class ReportsSource {
  /// The choices of the "Data" filter: pilot records first, then the simulated visits.
  Future<List<ReportData>> visitData();

  /// Simulated datasets of weekly case counts.
  Future<List<ReportData>> weeklyData();

  /// Active stations in RHU order.
  Future<List<StationInfo>> stations();

  /// Pilot visits from [from] to [to], both included. Row level security limits what each role gets.
  /// [who] limits them to one sex and/or age group; the database does it.
  Future<List<VisitRecord>> visits(DateTime from, DateTime to, ReportData data, {ReportWho who = ReportWho.everyone});

  /// The dashboard figures of a simulated dataset, added up in the database.
  Future<DashboardFigures> simulatedFigures(
    DateTime from,
    DateTime to,
    ReportData data,
    List<StationInfo> stations, {
    String? service,
    String? station,
    ReportWho who = ReportWho.everyone,
  });

  /// Patients per month and service of a simulated dataset, to compare the years. Empty for the pilot records.
  Future<List<MonthCount>> months(ReportData data);

  /// Simulated cases of a category per day. Empty when the weekly counts did not come from simulated visits.
  Future<List<(DateTime, int)>> dailyCases(ReportData data, {required String category, String? barangay});

  /// Booked patients who did not come, or null for simulated data.
  Future<int?> noShows(DateTime from, DateTime to, ReportData data);

  /// Outages that began in the period, or null for simulated data (it has none).
  Future<OutageSummary?> outages(DateTime from, DateTime to, ReportData data);

  /// Patients per barangay and service availed.
  /// Small counts are hidden after [who] is applied.
  Future<List<BarangayCount>> barangayCounts(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  });

  Future<List<WeeklyCount>> weeklyCounts(ReportData data);

  /// Primary diagnosis category counts by sex and age group. Health staff and admin only: anyone else gets none.
  /// Counts below the privacy limit come back with a null count.
  Future<List<DiagnosisCount>> diagnosisCounts(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  });

  /// What is missing from the records of the period, or null for simulated data.
  Future<DataQuality?> dataQuality(DateTime from, DateTime to, ReportData data);

  /// Reviews of one trend (a simulated dataset, a category, a barangay or null for all), newest first.
  Future<List<TrendReview>> trendReviews(ReportData data, {required String category, String? barangay});

  /// Saves a staff review of a trend. Only health staff and admin may; the database stamps who and writes the audit log.
  Future<void> addTrendReview(
    ReportData data, {
    required String category,
    String? barangay,
    required String method,
    required bool possibleIncrease,
    required String note,
  });

  /// Writes who exported what in `report_exports`.
  Future<void> logExport(
    String reportType, {
    DateTime? from,
    DateTime? to,
    required bool simulated,
    String format = 'csv',
    Map<String, Object?> filters = const {},
  });
}
