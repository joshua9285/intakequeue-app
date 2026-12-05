import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/core/constants.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:intakequeue_app/features/reports/widgets/report_export.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// The sample numbers, plus pilot records with a chosen number of weeks, and a note of what was exported.
class _Source extends SampleReportsSource {
  _Source({this.pilotWeeks = 0, this.hideSome = false});

  final int pilotWeeks;
  final bool hideSome;
  final logged = <(bool, Map<String, Object?>)>[];

  @override
  Future<List<ReportData>> weeklyData() async => const [ReportData.pilot, SampleReportsSource.builtIn];

  @override
  Future<List<WeeklyCount>> weeklyCounts(ReportData data) async {
    if (data.isSimulated) return super.weeklyCounts(data);
    var monday = DateTime(2020, 1, 6);
    final rows = <WeeklyCount>[];
    for (var i = 0; i < pilotWeeks; i++) {
      final (year, week) = isoWeekOf(monday);
      rows.add(WeeklyCount('Zone 1', 'Hypertension', year, week, 3 + i % 5));
      rows.add(WeeklyCount('Zone 2', 'Hypertension', year, week, 0, hidden: hideSome));
      monday = DateTime(monday.year, monday.month, monday.day + 7);
    }
    return rows;
  }

  @override
  Future<void> logExport(
    String reportType, {
    DateTime? from,
    DateTime? to,
    required bool simulated,
    String format = 'csv',
    Map<String, Object?> filters = const {},
  }) async => logged.add((simulated, filters));
}

Future<void> _open(WidgetTester t, _Source source) async {
  t.view.physicalSize = const Size(1536, 1800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), reports: source),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.reportsPrediction);
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    SampleReportsSource.forgetReviews();
    debugPdfSaver = null;
  });
  tearDown(() => debugPdfSaver = null);

  test('the ISO week of a Monday is the one mondayOf gives back', () {
    for (var year = 2019; year <= 2027; year++) {
      for (var week = 1; week <= 52; week++) {
        expect(isoWeekOf(mondayOf(year, week)), (year, week), reason: '$year week $week');
      }
    }
    expect(isoWeekOf(DateTime(2021, 1, 3)), (2020, 53), reason: 'a Sunday belongs to the week before');
    expect(isoWeekOf(DateTime(2026, 12, 31)), (2026, 53));
  });

  testWidgets('one category at a time, and its graph has a name', (t) async {
    await _open(t, _Source());
    expect(find.text('Categories'), findsNothing, reason: 'the list of every category graph is gone');
    final titles = find.textContaining('Weekly simulated cases and forecast:');
    expect(titles, findsOneWidget);
    final first = (t.widget(titles) as Text).data!;

    await t.tap(find.widgetWithText(DropdownMenuFormField<String>, 'Diagnosis category'));
    await t.pumpAndSettle();
    final options = find.byType(MenuItemButton);
    expect(options, findsWidgets);
    await t.tap(options.at(1));
    await t.pumpAndSettle();
    expect(find.textContaining('Weekly simulated cases and forecast:'), findsOneWidget);
    expect((t.widget(find.textContaining('Weekly simulated cases and forecast:')) as Text).data, isNot(first));
  });

  testWidgets('Every category (PDF) makes one PDF with a graph for each, and logs it', (t) async {
    final source = _Source();
    final saved = <(String, Uint8List)>[];
    debugPdfSaver = (name, bytes) {
      saved.add((name, bytes));
      return true;
    };
    await _open(t, source);
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(OutlinedButton, 'Save as PDF'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await t.tap(find.widgetWithText(OutlinedButton, 'Every category (PDF)'));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    });
    await t.pumpAndSettle();
    expect(saved.map((s) => s.$1), ['intakequeue-possible-trend.pdf', 'intakequeue-possible-trends-all.pdf']);
    expect(String.fromCharCodes(saved[1].$2.take(5)), '%PDF-');
    expect(saved[1].$2.length, greaterThan(saved[0].$2.length), reason: 'more graphs than the one category');
    expect(source.logged.last.$1, isTrue);
    expect(source.logged.last.$2, equals({'kind': 'all_categories'}));
  });

  testWidgets('pilot records with enough weeks open first, with their own label and the privacy notice', (t) async {
    await _open(t, _Source(pilotWeeks: 200, hideSome: true));
    expect(find.text(AppText.pilotTrendLabel), findsOneWidget);
    expect(find.text(AppText.simulatedLabel), findsNothing);
    expect(find.textContaining('Weekly cases and forecast: Hypertension'), findsOneWidget);
    expect(find.textContaining('below the privacy limit'), findsOneWidget);
  });

  testWidgets('pilot records without enough weeks fall back to the simulated data, and say so when chosen', (t) async {
    final source = _Source(pilotWeeks: 20);
    await _open(t, source);
    expect(find.text(AppText.simulatedLabel), findsOneWidget);

    await t.tap(find.widgetWithText(DropdownMenuFormField<ReportData>, 'Data'));
    await t.pumpAndSettle();
    await t.tap(find.text('Pilot records').last);
    await t.pumpAndSettle();
    expect(find.text('Not enough data; no prediction'), findsOneWidget);
    expect(find.text(AppText.pilotTrendLabel), findsOneWidget);
  });

  testWidgets('a pilot PDF is logged as real data, and a review of it is saved without a dataset', (t) async {
    final source = _Source(pilotWeeks: 200);
    debugPdfSaver = (_, _) => true;
    await _open(t, source);
    await t.runAsync(() async {
      await t.tap(find.widgetWithText(OutlinedButton, 'Save as PDF'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await t.pumpAndSettle();
    expect(source.logged.single.$1, isFalse, reason: 'not simulated');

    await t.tap(find.text('Mark as reviewed'));
    await t.pumpAndSettle();
    await t.enterText(
      find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
      'Seen by the nurse in charge.',
    );
    await t.tap(find.text('Save review'));
    await t.pumpAndSettle();
    expect(find.text('Seen by the nurse in charge.'), findsOneWidget);
  });
}
