import '../../../data/models/reports.dart';
import '../widgets/report_document.dart';

/// How many services the one-page summary lists, busiest first.
const pilotSummaryServices = 10;

/// The one page for the pilot test of IntakeQueue at the RHU: how many patients came, how long they waited,
/// who did not come, and how long the system was down. It covers the whole RHU, so a service or station
/// filter on the dashboard does not apply. Every figure is one the dashboard already shows; nothing here is new.
///
/// A simulated dataset has no emergencies, outages or per-visit statuses, so those lines are left out for it
/// rather than shown as zero. The survey results (usability, efficiency, reliability) are collected on paper or
/// in a form and are not computed here.
ReportDocument pilotSummary({
  required DashboardFigures figures,
  required String period,
  required String dataName,
  required bool simulated,
  int? noShows,
  OutageSummary? outages,
}) {
  final f = figures;
  final services = f.byService.take(pilotSummaryServices).toList();
  return ReportDocument(
    title: 'IntakeQueue pilot summary',
    period: period,
    dataName: dataName,
    simulated: simulated,
    notes: const [
      'Figures from the queue system for the pilot test at the Rural Health Unit.',
      'Wait is from joining the line to being called. Emergencies and outage records are not timed.',
      'Survey results (usability, efficiency, reliability) are collected separately and are not part of this page.',
    ],
    facts: [
      ('Patients (visits)', f.patients),
      if (!simulated) ('Completed visits', f.count('completed')),
      ('Booked', f.booked),
      ('Walk-in', f.walkIns),
      ('Average wait in the queue (min)', f.averageWait?.toStringAsFixed(1)),
      ('Average total time at the RHU (min)', f.averageTotal?.toStringAsFixed(1)),
      if (noShows != null) ('Booked patients who did not come (no-show)', noShows),
      if (!simulated) ...[
        ('Skipped or not served at a station', f.unservedSteps),
        ('Emergencies (not timed)', f.emergencies),
        ('Visits written in after an outage (not timed)', f.outage),
      ],
      if (outages != null) ...[
        ('Times the system was down', outages.count),
        ('Minutes worked on paper', outages.stillOpen ? '${outages.minutes} (an outage is still open)' : outages.minutes),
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
      ExportTable(
        heading: f.byService.length > services.length
            ? 'Services availed (the $pilotSummaryServices busiest of ${f.byService.length})'
            : 'Services availed',
        columns: const ['Service', 'Patients'],
        rows: [
          for (final (s, n) in services) [s, n],
        ],
      ),
    ],
  );
}
