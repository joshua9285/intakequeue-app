import '../../../core/constants.dart';

/// One table of a report: a heading, a header row and the rows under it.
class ExportTable {
  const ExportTable({required this.columns, required this.rows, this.heading, this.pdfLastRows});

  final String? heading;
  final List<Object?> columns;
  final List<List<Object?>> rows;

  /// A long table (every week of a trend) shows only its last rows in the PDF. The CSV always has them all.
  final int? pdfLastRows;
}

/// One line of a chart: [values] has one entry per label of the chart; null leaves a gap (a forecast starts late).
class ChartSeries {
  const ChartSeries(this.name, this.values, {this.forecast = false});

  final String name;
  final List<double?> values;

  /// Drawn in the second colour, as a forecast.
  final bool forecast;
}

/// A named chart of a report. Only the PDF draws it; the CSV has the same numbers in its tables.
class ExportChart {
  const ExportChart({required this.title, required this.xLabels, required this.series, this.note, this.unit = 'cases'});

  /// What the chart is, for example "Weekly cases and forecast: Hypertension, All barangays".
  final String title;
  final String? note;
  final String unit;

  /// One label for each point on the bottom axis, such as "2026 W14".
  final List<String> xLabels;
  final List<ChartSeries> series;
}

/// What a report says, kept apart from how it is saved. The CSV file and the PDF file are both made from this,
/// so the two can never disagree. Every report that can be exported builds one of these.
class ReportDocument {
  const ReportDocument({
    required this.title,
    required this.period,
    required this.dataName,
    required this.simulated,
    this.facts = const [],
    this.tables = const [],
    this.notes = const [],
    this.charts = const [],
    this.banner,
    this.signatures = const [],
  });

  /// "IntakeQueue dashboard".
  final String title;

  /// "Last 30 days", or "All weeks" when the report has no period.
  final String period;

  /// The dataset the numbers come from.
  final String dataName;

  /// True for a simulated dataset. The file then carries the required label on every page.
  final bool simulated;

  /// Label and value pairs shown first: the filters used and the key figures.
  final List<(String, Object?)> facts;
  final List<ExportTable> tables;

  /// Named charts, drawn between the facts and the tables of the PDF.
  final List<ExportChart> charts;

  /// A warning shown on every page of a report that is not simulated, like "Pilot records · … not a diagnosis".
  final String? banner;

  /// Lines to sign at the end of the PDF, like "Prepared by" and "Noted by". Not in the CSV.
  final List<String> signatures;

  /// The line at the top of every page: the simulated label, or [banner].
  String? get bannerText => simulated ? AppText.simulatedLabel : banner;

  /// Plain sentences about how to read the numbers, like "Counts, not rates."
  final List<String> notes;

  /// The CSV file: the same content as rows, tables one after the other with an empty line between.
  List<List<Object?>> toCsvRows() => [
    [title, period],
    ['Data', simulated ? 'SIMULATED: $dataName' : dataName],
    if (bannerText case final b?) [b],
    for (final n in notes) [n],
    for (final (label, value) in facts) [label, value],
    for (final t in tables) ...[[], t.columns, ...t.rows],
  ];
}
