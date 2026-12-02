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

  /// Visits from [from] to [to], both included. Row level security limits what each role gets.
  Future<List<VisitRecord>> visits(DateTime from, DateTime to, ReportData data);

  /// Booked patients who did not come, or null for simulated data.
  Future<int?> noShows(DateTime from, DateTime to, ReportData data);

  /// Patients per barangay and service availed.
  Future<List<BarangayCount>> barangayCounts(DateTime from, DateTime to, ReportData data);

  Future<List<WeeklyCount>> weeklyCounts(ReportData data);

  /// Writes who exported what in `report_exports`.
  Future<void> logExport(String reportType, {DateTime? from, DateTime? to, required bool simulated});
}
