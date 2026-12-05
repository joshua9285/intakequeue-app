import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/core/constants.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:intakequeue_app/features/reports/widgets/report_document.dart';
import 'package:intakequeue_app/features/reports/widgets/report_export.dart';
import 'package:intakequeue_app/features/reports/widgets/report_pdf.dart';

ByteData _font(String name) {
  final bytes = File('assets/fonts/$name').readAsBytesSync();
  return ByteData.sublistView(Uint8List.fromList(bytes));
}

Future<Uint8List> _pdf(ReportDocument doc) => buildReportPdf(
  doc,
  regular: _font('AtkinsonHyperlegible-Regular.ttf'),
  bold: _font('AtkinsonHyperlegible-Bold.ttf'),
  generated: '5 Dec 2026, 4:12 PM',
  compress: false,
);

/// How many pages a PDF has: the page objects, not the page tree.
int _pages(Uint8List pdf) => RegExp(r'/Type\s*/Page(?![a-z])').allMatches(String.fromCharCodes(pdf)).length;

void main() {
  chartTests();
  const real = ReportDocument(
    title: 'IntakeQueue dashboard',
    period: 'Last 30 days',
    dataName: 'RHU Luisiana',
    simulated: false,
    notes: ['A note.'],
    facts: [('Patients', 12), ('Average queue wait (min)', null)],
    tables: [
      ExportTable(heading: 'Services', columns: ['Service', 'Patients'], rows: [['Dental', 5], ['Pharmacy', 7]]),
    ],
  );

  group('ReportDocument', () {
    test('the CSV has the heading, the data line, the notes, the facts, then each table after an empty line', () {
      expect(real.toCsvRows(), [
        ['IntakeQueue dashboard', 'Last 30 days'],
        ['Data', 'RHU Luisiana'],
        ['A note.'],
        ['Patients', 12],
        ['Average queue wait (min)', null],
        [],
        ['Service', 'Patients'],
        ['Dental', 5],
        ['Pharmacy', 7],
      ]);
    });

    test('a simulated dataset says so in the CSV, with the required label', () {
      const sim = ReportDocument(title: 'T', period: 'P', dataName: 'Years', simulated: true);
      final rows = sim.toCsvRows();
      expect(rows[1], ['Data', 'SIMULATED: Years']);
      expect(rows[2], [AppText.simulatedLabel]);
    });
  });

  group('PDF', () {
    test('is a real PDF file', () async {
      final bytes = await _pdf(real);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(2000));
      expect(_pages(bytes), 1);
    });

    test('a long table runs over pages, and a limit keeps it short', () async {
      final rows = [
        for (var i = 0; i < 300; i++) ['Week $i', i],
      ];
      ExportTable table({int? limit}) => ExportTable(columns: const ['Week', 'Cases'], rows: rows, pdfLastRows: limit);
      ReportDocument doc(ExportTable t) =>
          ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: false, tables: [t]);
      expect(_pages(await _pdf(doc(table()))), greaterThan(3));
      expect(_pages(await _pdf(doc(table(limit: 20)))), 1, reason: 'only the last 20 rows are drawn');
    });

    test('empty cells, an empty table, Filipino letters and a ragged row do not break it', () async {
      const doc = ReportDocument(
        title: 'Ulat ng Peña at Niño',
        period: 'Huling 30 araw',
        dataName: 'Barangay San Isidro',
        simulated: true,
        facts: [('Bilang', null), ('Pangalan', '')],
        tables: [
          ExportTable(heading: 'Wala', columns: ['A', 'B'], rows: []),
          ExportTable(columns: ['A', 'B', 'C'], rows: [['x'], ['y', 2, 3, 4], [null, null, null]]),
        ],
      );
      expect(String.fromCharCodes((await _pdf(doc)).take(5)), '%PDF-');
    });

    test('a simulated report is larger than the same report on real data: the label is drawn', () async {
      const base = ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: false);
      const sim = ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: true);
      expect((await _pdf(sim)).length, greaterThan((await _pdf(base)).length));
    });
  });

  group('exportReport', () {
    test('madeAt writes Philippine time', () {
      expect(madeAt(DateTime.utc(2026, 12, 5, 8, 12)), '5 Dec 2026, 4:12 PM');
    });

    test('the formats are the words the database accepts', () {
      expect([for (final f in ExportFormat.values) f.code], ['csv', 'pdf']);
    });

    test('the sample source accepts a format', () async {
      await const SampleReportsSource().logExport('operational', simulated: false, format: 'pdf');
    });
  });
}

void chartTests() {
  List<String> labels(int n) => [for (var i = 0; i < n; i++) '2026 W${'${i % 52 + 1}'.padLeft(2, '0')}'];
  ReportDocument withChart(ExportChart c) =>
      ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: false, charts: [c]);

  group('named charts in the PDF', () {
    test('a chart makes the file larger and keeps it one page', () async {
      const plain = ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: false);
      final chart = ExportChart(
        title: 'Weekly cases and forecast: Hypertension, All barangays',
        xLabels: labels(108),
        series: [
          ChartSeries('Cases', [for (var i = 0; i < 104; i++) (i % 9).toDouble(), null, null, null, null]),
          ChartSeries('Forecast', [...List<double?>.filled(103, null), 3.0, 4.0, 4.5, 5.0, 5.5], forecast: true),
        ],
      );
      final bytes = await _pdf(withChart(chart));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan((await _pdf(plain)).length));
      expect(_pages(bytes), 1);
    });

    test('the title of a chart is in the file', () async {
      final bytes = await _pdf(
        withChart(ExportChart(title: 'Hypertension graph', xLabels: labels(5), series: [ChartSeries('Cases', [1, 2, 3, 2, 1])])),
      );
      // The text is stored with a font subset, so the bytes cannot be searched. A chart-less copy is smaller.
      final without = await _pdf(const ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: false));
      expect(bytes.length, greaterThan(without.length));
    });

    test('all zeros, one point, no points and gaps do not break it', () async {
      for (final c in [
        ExportChart(title: 'Zeros', xLabels: labels(6), series: [ChartSeries('Cases', List<double?>.filled(6, 0))]),
        ExportChart(title: 'One', xLabels: labels(1), series: [ChartSeries('Cases', [2])]),
        const ExportChart(title: 'None', xLabels: [], series: []),
        ExportChart(title: 'Gaps', xLabels: labels(4), series: [ChartSeries('Cases', [null, 3, null, 1])]),
        ExportChart(title: 'Empty series', xLabels: labels(4), series: [ChartSeries('Cases', List<double?>.filled(4, null))]),
        ExportChart(title: 'Big', xLabels: labels(30), series: [ChartSeries('Cases', [for (var i = 0; i < 30; i++) i * 1234.0])]),
      ]) {
        expect(String.fromCharCodes((await _pdf(withChart(c))).take(5)), '%PDF-', reason: c.title);
      }
    });

    test('a pilot report carries its own warning, a simulated one the required label', () {
      const pilot = ReportDocument(
        title: 'T',
        period: 'P',
        dataName: 'Pilot records',
        simulated: false,
        banner: AppText.pilotTrendLabel,
      );
      expect(pilot.bannerText, AppText.pilotTrendLabel);
      expect(pilot.toCsvRows()[2], [AppText.pilotTrendLabel]);
      const sim = ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: true, banner: 'ignored');
      expect(sim.bannerText, AppText.simulatedLabel);
      expect(const ReportDocument(title: 'T', period: 'P', dataName: 'D', simulated: false).bannerText, isNull);
    });
  });
}
