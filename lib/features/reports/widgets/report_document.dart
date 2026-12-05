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

  /// Plain sentences about how to read the numbers, like "Counts, not rates."
  final List<String> notes;

  /// The CSV file: the same content as rows, tables one after the other with an empty line between.
  List<List<Object?>> toCsvRows() => [
    [title, period],
    ['Data', simulated ? 'SIMULATED: $dataName' : dataName],
    if (simulated) [AppText.simulatedLabel],
    for (final n in notes) [n],
    for (final (label, value) in facts) [label, value],
    for (final t in tables) ...[[], t.columns, ...t.rows],
  ];
}
