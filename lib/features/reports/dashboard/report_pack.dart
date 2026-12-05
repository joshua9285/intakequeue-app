import '../../../data/models/reports.dart';
import '../widgets/report_document.dart';

/// How many barangays the pack lists, busiest first. The rest are in the barangay map.
const reportPackBarangays = 12;

/// How many diagnosis categories the pack lists, biggest first.
const reportPackDiagnoses = 10;

/// The longest run of months the pack shows as columns; a longer period shows its latest months only.
const reportPackMonths = 12;

/// Patients per service in each month of the period. Pilot records are counted from their visits; a simulated
/// dataset comes added up, so its [months] are used. Returns the columns and the rows, busiest service first,
/// with a total row at the end.
(List<String>, List<List<Object?>>) servicesByMonth({
  required DashboardFigures figures,
  required List<MonthCount> months,
  required bool simulated,
}) {
  final counts = <String, Map<(int, int), int>>{};
  if (simulated) {
    // A month counts when its last day with a visit is inside the period, or it starts inside it.
    for (final m in months) {
      final first = DateTime(m.year, m.month);
      if (m.lastDay.isBefore(figures.from) || first.isAfter(figures.to)) continue;
      counts.putIfAbsent(m.service, () => {})[(m.year, m.month)] = m.patients;
    }
  } else {
    for (final v in figures.visits) {
      final month = counts.putIfAbsent(v.serviceName, () => {});
      month[(v.date.year, v.date.month)] = (month[(v.date.year, v.date.month)] ?? 0) + 1;
    }
  }
  final keys = {for (final m in counts.values) ...m.keys}.toList()
    ..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  final shown = keys.length > reportPackMonths ? keys.sublist(keys.length - reportPackMonths) : keys;
  const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  int sum(Map<(int, int), int> m) => shown.fold<int>(0, (t, k) => t + (m[k] ?? 0));
  final services = counts.entries.toList()..sort((a, b) => sum(b.value).compareTo(sum(a.value)));
  return (
    ['Service', for (final (y, m) in shown) '${names[m - 1]} $y', 'Total'],
    [
      for (final s in services) [s.key, for (final k in shown) s.value[k] ?? 0, sum(s.value)],
      if (services.isNotEmpty)
        [
          'All services',
          for (final k in shown) services.fold<int>(0, (t, s) => t + (s.value[k] ?? 0)),
          services.fold<int>(0, (t, s) => t + sum(s.value)),
        ],
    ],
  );
}

/// The multi-page report for a month, a quarter or a year, for the Rural Health Unit and for the municipal health
/// office: the pilot summary, services by month, where patients come from, the busiest days, the leading diagnosis
/// categories, and what is missing from the records. Counts and times only; never a name, never a rate.
///
/// [diagnoses] is null for staff who may not see diagnosis categories, or when they could not be loaded: the pack then
/// says so instead of leaving a gap. It is a summary from IntakeQueue, not a FHSIS report: the RHU decides what to send.
ReportDocument reportPack({
  required DashboardFigures figures,
  required String period,
  required String dataName,
  required bool simulated,
  required int targetMinutes,
  List<MonthCount> months = const [],
  List<BarangayCount> barangays = const [],
  List<DiagnosisCount>? diagnoses,
  DataQuality? quality,
  int? noShows,
  OutageSummary? outages,
}) {
  final f = figures;
  final (within, finished) = f.withinTarget(targetMinutes);
  final (monthColumns, monthRows) = servicesByMonth(figures: f, months: months, simulated: simulated);
  final places = BarangayTotal.of(barangays);
  final placeRows = places.entries.toList()
    ..sort((a, b) {
      final byCount = b.value.patients.compareTo(a.value.patients);
      return byCount != 0 ? byCount : a.key.compareTo(b.key);
    });
  final diagnosisTable = diagnoses == null
      ? const <DiagnosisRow>[]
      : diagnosisRows(diagnoses).take(reportPackDiagnoses).toList();
  final anyHidden = places.values.any((t) => t.hidden) || (diagnoses ?? const []).any((d) => d.cases == null);

  return ReportDocument(
    title: 'IntakeQueue report pack',
    period: period,
    dataName: dataName,
    simulated: simulated,
    notes: [
      'A summary from the IntakeQueue system of the Rural Health Unit. Counts and times only: no names, no rates. '
          'It is not a FHSIS report; the RHU decides what to send and to whom.',
      'Wait is from joining the line to being called. Emergencies and outage records are not timed.',
      if (anyHidden) 'A count below the privacy limit is hidden: "few" stands for a hidden count, and a number with + means at least that many.',
    ],
    facts: [
      ('Patients (visits)', f.patients),
      ('Booked', f.booked),
      ('Walk-in', f.walkIns),
      ('Average wait in the queue (min)', f.averageWait?.toStringAsFixed(1)),
      ('Average total time at the RHU (min)', f.averageTotal?.toStringAsFixed(1)),
      if (finished > 0)
        (
          'Finished within $targetMinutes minutes of arrival',
          '$within of $finished (${(100 * within / finished).round()}%)',
        ),
      if (noShows != null) ('Booked patients who did not come (no-show)', noShows),
      if (outages != null) ...[
        ('Times the system was down', outages.count),
        ('Minutes worked on paper', outages.minutes),
      ],
    ],
    tables: [
      ExportTable(
        heading: 'Waiting and service time by station',
        columns: const ['Station', 'Served', 'Average wait (min)', 'Average service (min)', 'Skipped or not served'],
        rows: [
          for (final s in f.stations)
            [s.station.name, s.served, s.wait?.toStringAsFixed(1), s.service?.toStringAsFixed(1), s.unserved],
        ],
      ),
      if (monthRows.isNotEmpty)
        ExportTable(heading: 'Patients per service, by month', columns: monthColumns, rows: monthRows),
      ExportTable(
        heading: 'Where patients come from (barangays with the most patients)',
        columns: const ['Barangay', 'Patients'],
        rows: [
          for (final e in placeRows.take(reportPackBarangays)) [e.key, e.value.label],
        ],
      ),
      ExportTable(
        heading: 'Patients by day of the week',
        columns: const ['Day', 'Patients', 'On a day with patients (average)'],
        rows: [
          for (final d in f.byWeekday) [d.name, d.patients, d.average?.toStringAsFixed(1)],
        ],
      ),
      if (diagnoses != null && diagnosisTable.isNotEmpty)
        ExportTable(
          heading: 'Leading diagnosis categories (primary diagnosis chosen by the health professional)',
          columns: const ['Diagnosis category', 'Total', 'Female', 'Male'],
          rows: [
            for (final r in diagnosisTable) [r.category, r.total.label, r.bySex['F']?.label, r.bySex['M']?.label],
          ],
        ),
      if (quality != null)
        ExportTable(
          heading: 'What is missing from the records',
          columns: const ['Item', 'Count', 'Out of'],
          rows: [
            ['Visits without a barangay', quality.noBarangay, quality.visits],
            ['Finished steps with a missing time', quality.stepsMissingTimes, null],
            if (quality.withoutDiagnosis != null)
              ['Consultations without a diagnosis category', quality.withoutDiagnosis, quality.consultations],
          ],
        ),
    ],
    signatures: const ['Prepared by', 'Noted by'],
  );
}
