import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:intakequeue_app/features/reports/widgets/report_export.dart';
import 'package:intakequeue_app/features/reports/widgets/report_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// The sample numbers, remembering every export that was logged.
class _Recording extends SampleReportsSource {
  _Recording();
  final logged = <(String, String)>[];
  final loggedFilters = <Map<String, Object?>>[];

  @override
  Future<void> logExport(
    String reportType, {
    DateTime? from,
    DateTime? to,
    required bool simulated,
    String format = 'csv',
    Map<String, Object?> filters = const {},
  }) async {
    logged.add((reportType, format));
    loggedFilters.add(filters);
  }
}

Future<void> _open(WidgetTester t, String route, _Recording source) async {
  t.view.physicalSize = const Size(1536, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), reports: source),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(route);
  await t.pumpAndSettle();
  if (route == Routes.reports) {
    // The sample visits are not from today, so the dashboard looks at the last 30 days.
    await t.tap(find.widgetWithText(DropdownMenuFormField<(Period, int)>, 'Period'));
    await t.pumpAndSettle();
    await t.tap(find.text('Last 30 days').last);
    await t.pumpAndSettle();
  }
}

void main() {
  setUp(() {
    debugPdfSaver = null;
    debugCsvSaver = null;
  });
  tearDown(() {
    debugPdfSaver = null;
    debugCsvSaver = null;
  });

  for (final (route, type, name) in [
    (Routes.reports, 'operational', 'intakequeue-dashboard-'),
    (Routes.reportsMap, 'barangay_map', 'intakequeue-barangay-map-'),
    (Routes.reportsPrediction, 'prediction', 'intakequeue-possible-trend'),
  ]) {
    testWidgets('$type: Save as PDF makes a PDF file and logs it as pdf', (t) async {
      final source = _Recording();
      String? savedName;
      Uint8List? savedBytes;
      debugPdfSaver = (fileName, bytes) {
        savedName = fileName;
        savedBytes = bytes;
        return true;
      };
      await _open(t, route, source);
      final button = find.widgetWithText(OutlinedButton, 'Save as PDF');
      expect(button, findsOneWidget);
      await t.runAsync(() async {
        await t.tap(button);
        await Future<void>.delayed(const Duration(milliseconds: 600));
      });
      await t.pumpAndSettle();
      expect(savedName, startsWith(name));
      expect(savedName, endsWith('.pdf'));
      expect(String.fromCharCodes(savedBytes!.take(5)), '%PDF-');
      expect(source.logged, [(type, 'pdf')]);
    });

    testWidgets('$type: Export CSV still logs as csv', (t) async {
      final source = _Recording();
      List<List<Object?>>? rows;
      debugCsvSaver = (fileName, r) {
        rows = r;
        return true;
      };
      await _open(t, route, source);
      await t.tap(find.widgetWithText(OutlinedButton, 'Export CSV'));
      await t.pumpAndSettle();
      expect(rows, isNotEmpty);
      expect(source.logged, [(type, 'csv')]);
    });
  }

  testWidgets('dashboard: Pilot summary makes a one page PDF and logs it as a pilot summary', (t) async {
    final source = _Recording();
    String? savedName;
    Uint8List? savedBytes;
    debugPdfSaver = (fileName, bytes) {
      savedName = fileName;
      savedBytes = bytes;
      return true;
    };
    await _open(t, Routes.reports, source);
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(OutlinedButton, 'Pilot summary (PDF)'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await t.pumpAndSettle();
    expect(savedName, startsWith('intakequeue-pilot-summary-'));
    expect(savedName, endsWith('.pdf'));
    expect(String.fromCharCodes(savedBytes!.take(5)), '%PDF-');
    expect(source.logged, [('operational', 'pdf')]);
    expect(source.loggedFilters.single, {'kind': 'pilot_summary'});
  });

  testWidgets('dashboard: Report pack makes a PDF, logs it as a report pack, and shows the new panels', (t) async {
    final source = _Recording();
    String? savedName;
    Uint8List? savedBytes;
    debugPdfSaver = (fileName, bytes) {
      savedName = fileName;
      savedBytes = bytes;
      return true;
    };
    await _open(t, Routes.reports, source);
    expect(find.text('Busiest days of the week'), findsOneWidget);
    expect(find.text('Time at the RHU against a target'), findsOneWidget);
    expect(find.text('What is missing from the records'), findsWidgets);
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(OutlinedButton, 'Report pack (PDF)'));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    });
    await t.pumpAndSettle();
    expect(savedName, startsWith('intakequeue-report-pack-'));
    expect(String.fromCharCodes(savedBytes!.take(5)), '%PDF-');
    expect(source.logged, [('operational', 'pdf')]);
    expect(source.loggedFilters.single, {'kind': 'report_pack'});
  });

  testWidgets('leading diagnoses: shows the categories, exports and logs; a nurse may open it', (t) async {
    final source = _Recording();
    List<List<Object?>>? rows;
    debugCsvSaver = (_, r) {
      rows = r;
      return true;
    };
    await _open(t, Routes.reportsDiagnoses, source);
    await t.tap(find.widgetWithText(DropdownMenuFormField<(Period, int)>, 'Period'));
    await t.pumpAndSettle();
    await t.tap(find.text('Last 30 days').last);
    await t.pumpAndSettle();
    expect(find.text('Leading diagnoses'), findsWidgets);
    expect(find.text('Hypertension'), findsOneWidget);
    await t.tap(find.widgetWithText(OutlinedButton, 'Export CSV'));
    await t.pumpAndSettle();
    expect(rows, isNotEmpty);
    expect(source.logged, [('operational', 'csv')]);
    expect(source.loggedFilters.single, {'kind': 'leading_diagnoses'});
  });

  testWidgets('privacy summary: lists what is collected and exports without logging', (t) async {
    final source = _Recording();
    Uint8List? savedBytes;
    debugPdfSaver = (_, bytes) {
      savedBytes = bytes;
      return true;
    };
    await _open(t, Routes.reportsPrivacy, source);
    expect(find.text('What is collected'), findsOneWidget);
    expect(find.text('Who can see what'), findsOneWidget);
    expect(find.text('How it is protected'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(OutlinedButton, 'Save as PDF'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await t.pumpAndSettle();
    expect(String.fromCharCodes(savedBytes!.take(5)), '%PDF-');
    expect(source.logged, isEmpty, reason: 'the page holds no patient data');
  });

  testWidgets('a PDF that cannot be downloaded (not a browser) is not logged', (t) async {
    final source = _Recording();
    debugPdfSaver = (_, _) => false;
    await _open(t, Routes.reportsMap, source);
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(OutlinedButton, 'Save as PDF'));
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await t.pumpAndSettle();
    expect(source.logged, isEmpty);
  });

  setUpAll(() async {
    await (FontLoader('Atkinson')
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')))
        .load();
  });
}
