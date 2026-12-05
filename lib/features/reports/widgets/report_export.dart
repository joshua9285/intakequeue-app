import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import 'report_document.dart';
import 'report_pdf.dart';
import 'save_csv.dart';
import 'save_pdf.dart';

/// The two files a report can be saved as. The names are what `report_exports.file_format` stores.
enum ExportFormat {
  csv('csv'),
  pdf('pdf');

  const ExportFormat(this.code);
  final String code;
}

/// "5 Dec 2026, 4:12 PM" in Philippine time, for the footer of a PDF.
String madeAt([DateTime? now]) {
  final ph = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 8));
  return '${Fmt.date(ph)}, ${Fmt.time(ph)}';
}

/// A test replaces these to read the file instead of downloading it. Null in the app.
@visibleForTesting
bool Function(String fileName, List<List<Object?>> rows)? debugCsvSaver;
@visibleForTesting
bool Function(String fileName, Uint8List bytes)? debugPdfSaver;

/// Saves [doc] as a CSV or PDF file called [fileName] (without the ending) and records the export.
/// [log] writes the row in `report_exports`; if it fails the file is still saved and the person is told.
Future<void> exportReport(
  BuildContext context, {
  required ReportDocument doc,
  required String fileName,
  required ExportFormat format,
  required Future<void> Function(String format) log,
}) async {
  final bool saved;
  switch (format) {
    case ExportFormat.csv:
      saved = (debugCsvSaver ?? saveCsv)('$fileName.csv', doc.toCsvRows());
    case ExportFormat.pdf:
      final regular = await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf');
      final bold = await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf');
      final bytes = await buildReportPdf(doc, regular: regular, bold: bold, generated: madeAt());
      saved = (debugPdfSaver ?? savePdf)('$fileName.pdf', bytes);
  }
  if (!saved) return;
  try {
    await log(format.code);
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Downloaded, but the export was not logged.')));
    }
  }
}

/// The two buttons every report has next to Refresh.
List<Widget> exportButtons({required bool enabled, required void Function(ExportFormat) onExport}) => [
  OutlinedButton.icon(
    onPressed: enabled ? () => onExport(ExportFormat.csv) : null,
    icon: const Icon(Icons.download_outlined),
    label: const Text('Export CSV'),
  ),
  OutlinedButton.icon(
    onPressed: enabled ? () => onExport(ExportFormat.pdf) : null,
    icon: const Icon(Icons.picture_as_pdf_outlined),
    label: const Text('Save as PDF'),
  ),
];
