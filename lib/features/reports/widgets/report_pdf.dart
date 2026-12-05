import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/constants.dart';
import 'report_document.dart';

const _ink = PdfColor.fromInt(0xFF1B3A44);
const _muted = PdfColor.fromInt(0xFF5A6B72);
const _line = PdfColor.fromInt(0xFFC5D0D4);
const _band = PdfColor.fromInt(0xFFE8EEF0);
const _warn = PdfColor.fromInt(0xFFFFF1C2);

/// A report as a PDF file: A4, the title and period on top, the facts, then each table. A table that runs
/// over a page continues on the next one with its header row repeated. A simulated dataset carries the
/// required label at the top of every page. Only counts and times: a report never holds a patient name.
///
/// [regular] and [bold] are font files with the full Latin range, so Filipino words print correctly.
/// [generated] is the date and time text shown in the footer. A test sets [compress] to false to read the file's structure.
Future<Uint8List> buildReportPdf(
  ReportDocument doc, {
  required ByteData regular,
  required ByteData bold,
  required String generated,
  bool compress = true,
}) async {
  final pdf = pw.Document(
    compress: compress,
    theme: pw.ThemeData.withFont(base: pw.Font.ttf(regular), bold: pw.Font.ttf(bold)),
    title: doc.title,
    author: 'IntakeQueue',
    subject: '${doc.title}, ${doc.period}',
  );

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 36),
      header: (context) => _header(doc),
      footer: (context) => _footer(context, generated),
      build: (context) => [
        pw.Text(
          doc.title,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          '${doc.period}  |  ${doc.simulated ? 'Simulated dataset' : 'Data'}: ${doc.dataName}',
          style: const pw.TextStyle(fontSize: 11, color: _muted),
        ),
        pw.SizedBox(height: 10),
        for (final n in doc.notes)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Text(n, style: const pw.TextStyle(fontSize: 10, color: _muted)),
          ),
        if (doc.facts.isNotEmpty) ...[pw.SizedBox(height: 6), _facts(doc.facts)],
        for (final c in doc.charts) ..._chart(c),
        for (final t in doc.tables) ..._table(t),
        if (doc.signatures.isNotEmpty) _signatures(doc.signatures),
      ],
    ),
  );
  return pdf.save();
}

pw.Widget _header(ReportDocument doc) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
  children: [
    pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          'IntakeQueue',
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink),
        ),
        pw.Text(AppText.siteName, style: const pw.TextStyle(fontSize: 10, color: _muted)),
      ],
    ),
    pw.Divider(color: _line, height: 8, thickness: 0.6),
    if (doc.bannerText case final banner?)
      pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 8),
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: pw.BoxDecoration(color: _warn, borderRadius: pw.BorderRadius.circular(4)),
        child: pw.Text(
          banner,
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink),
        ),
      )
    else
      pw.SizedBox(height: 4),
  ],
);

pw.Widget _footer(pw.Context context, String generated) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 8),
  child: pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text(
        'Made $generated. Counts and times only: no patient names or records.',
        style: const pw.TextStyle(fontSize: 8, color: _muted),
      ),
      pw.Text(
        'Page ${context.pageNumber} of ${context.pagesCount}',
        style: const pw.TextStyle(fontSize: 8, color: _muted),
      ),
    ],
  ),
);

pw.Widget _facts(List<(String, Object?)> facts) => pw.Table(
  columnWidths: const {0: pw.FlexColumnWidth(2), 1: pw.FlexColumnWidth(3)},
  border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.4)),
  children: [
    for (final (label, value) in facts)
      pw.TableRow(
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
            child: pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: _muted)),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
            child: pw.Text(
              _cell(value),
              style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink),
            ),
          ),
        ],
      ),
  ],
);

List<pw.Widget> _table(ExportTable t) {
  var rows = t.rows;
  String? cut;
  final limit = t.pdfLastRows;
  if (limit != null && rows.length > limit) {
    cut = 'Shows the last $limit of ${rows.length} rows. The CSV file has all of them.';
    rows = rows.sublist(rows.length - limit);
  }
  // A column of numbers lines up on the right.
  final numeric = {
    for (var c = 0; c < t.columns.length; c++)
      if (rows.isNotEmpty && rows.every((r) => c < r.length && _isNumber(r[c]))) c: pw.Alignment.centerRight,
  };
  return [
    pw.SizedBox(height: 14),
    if (t.heading != null)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 4),
        child: pw.Text(
          t.heading!,
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _ink),
        ),
      ),
    if (rows.isEmpty)
      pw.Text('No rows.', style: const pw.TextStyle(fontSize: 10, color: _muted))
    else
      pw.TableHelper.fromTextArray(
        headers: [for (final c in t.columns) _cell(c)],
        data: [
          for (final r in rows) [for (var i = 0; i < t.columns.length; i++) _cell(i < r.length ? r[i] : null)],
        ],
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _ink),
        cellStyle: const pw.TextStyle(fontSize: 9, color: _ink),
        headerDecoration: const pw.BoxDecoration(color: _band),
        headerAlignment: pw.Alignment.centerLeft,
        headerAlignments: numeric,
        cellAlignment: pw.Alignment.centerLeft,
        cellAlignments: numeric,
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        border: const pw.TableBorder(
          bottom: pw.BorderSide(color: _line, width: 0.6),
          horizontalInside: pw.BorderSide(color: _line, width: 0.4),
        ),
        oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF6F9FA)),
      ),
    if (cut != null)
      pw.Padding(
        padding: const pw.EdgeInsets.only(top: 4),
        child: pw.Text(cut, style: const pw.TextStyle(fontSize: 8, color: _muted)),
      ),
  ];
}

/// An empty value is a dash, so a missing figure is never read as zero.
String _cell(Object? v) => v == null || '$v'.isEmpty ? '-' : '$v';

bool _isNumber(Object? v) => v is num || (v is String && RegExp(r'^[\d.,%+\-]+\+?$').hasMatch(v) && v != '-');

const _actual = PdfColor.fromInt(0xFF1F6F8B);
const _forecast = PdfColor.fromInt(0xFFC77700);

/// A named line chart: a title, the legend, and the lines on a grid. A series with gaps starts where its first value is.
List<pw.Widget> _chart(ExportChart c) {
  final n = c.xLabels.length;
  if (n < 2) return const [];
  final top = c.series.expand((s) => s.values).whereType<double>().fold<double>(0, (m, v) => v > m ? v : m);
  // A y axis in 4 steps of a round size, so the numbers on it read easily.
  final step = _niceStep(top / 4);
  final yTicks = [for (var i = 0; i <= 4; i++) i * step];
  // At most 7 labels on the bottom, whatever the number of points.
  final every = n <= 7 ? 1 : (n / 7).ceil();
  // The axis must end at the last point, or the line would run past it.
  final xTicks = [for (var i = 0; i < n; i += every) i];
  if (xTicks.last != n - 1) {
    if (n - 1 - xTicks.last < every / 2 && xTicks.length > 1) {
      xTicks.last = n - 1;
    } else {
      xTicks.add(n - 1);
    }
  }
  const small = pw.TextStyle(fontSize: 7, color: _muted);
  // One block: the title, the legend and the graph move to the next page together.
  return [
    pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(height: 14),
        pw.Text(
          c.title,
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _ink),
        ),
        if (c.note != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text(c.note!, style: const pw.TextStyle(fontSize: 8, color: _muted)),
          ),
        pw.SizedBox(height: 6),
        pw.Row(
          children: [
            for (final s in c.series) ...[
              pw.Container(width: 18, height: 3, color: s.forecast ? _forecast : _actual),
              pw.SizedBox(width: 4),
              pw.Text(s.name, style: const pw.TextStyle(fontSize: 8, color: _ink)),
              pw.SizedBox(width: 14),
            ],
            pw.Text('Vertical axis: ${c.unit}', style: small),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.SizedBox(
          height: 150,
          child: pw.Chart(
            grid: pw.CartesianGrid(
              xAxis: pw.FixedAxis<int>(
                xTicks,
                format: (v) => c.xLabels[v.toInt()],
                textStyle: small,
                divisions: false,
                color: _line,
              ),
              yAxis: pw.FixedAxis<num>(
                yTicks,
                format: (v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1),
                textStyle: small,
                divisions: true,
                divisionsColor: _band,
                color: _line,
              ),
            ),
            datasets: [
              for (final s in c.series)
                if (s.values.whereType<double>().isNotEmpty)
                  pw.LineDataSet(
                    data: [
                      for (var i = 0; i < n; i++)
                        if (i < s.values.length && s.values[i] != null) pw.PointChartValue(i.toDouble(), s.values[i]!),
                    ],
                    color: s.forecast ? _forecast : _actual,
                    lineWidth: 1.4,
                    drawPoints: s.values.whereType<double>().length <= 8,
                    pointSize: 2.2,
                  ),
            ],
          ),
        ),
      ],
    ),
  ];
}

/// 1, 2, 5, 10, 20, 50 ...: the next round step at or above [raw].
double _niceStep(double raw) {
  if (raw <= 1) return 1;
  var mag = 1.0;
  while (mag * 10 <= raw) {
    mag *= 10;
  }
  for (final m in const [1.0, 2.0, 5.0, 10.0]) {
    if (m * mag >= raw) return m * mag;
  }
  return 10 * mag;
}

/// Lines for a name, a position and a date to be written by hand. The block moves to the next page as a whole.
pw.Widget _signatures(List<String> labels) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 36),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      for (final label in labels)
        pw.Expanded(
          child: pw.Padding(
            padding: const pw.EdgeInsets.only(right: 24),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(height: 0.7, color: _ink),
                pw.SizedBox(height: 4),
                pw.Text(label, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _ink)),
                pw.Text('Name, position and date', style: const pw.TextStyle(fontSize: 8, color: _muted)),
              ],
            ),
          ),
        ),
    ],
  ),
);
