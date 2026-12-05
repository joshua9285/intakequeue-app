import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/core/widgets/simulated_data_label.dart';
import 'package:intakequeue_app/data/models/forecast.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/reports_source.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:intakequeue_app/features/reports/dashboard/compare_years.dart';
import 'package:intakequeue_app/features/reports/widgets/report_page.dart';
import 'package:intakequeue_app/features/reports/widgets/save_csv.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Nothing recorded, or only the given barangay counts.
class _Fake extends SampleReportsSource {
  const _Fake({this.counts = const []});
  final List<BarangayCount> counts;
  @override
  Future<List<VisitRecord>> visits(DateTime from, DateTime to, ReportData data, {ReportWho who = ReportWho.everyone}) async => [];
  @override
  Future<List<BarangayCount>> barangayCounts(DateTime from, DateTime to, ReportData data, {ReportWho who = ReportWho.everyone}) async => counts;
  @override
  Future<List<WeeklyCount>> weeklyCounts(ReportData data) async => const [WeeklyCount('Zone 1', 'Flu', 2026, 1, 2)];
}

Future<void> open(WidgetTester t, String route, double width, {ReportsSource? source, bool dark = false}) async {
  t.view.physicalSize = Size(width, 1000);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
  await t.pumpWidget(
    IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), reports: source),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(route);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await (FontLoader('Familjen')..addFont(rootBundle.load('assets/fonts/FamiljenGrotesk.ttf'))).load();
    await (FontLoader('Atkinson')
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')))
        .load();
  });

  List<WeekPoint> points(Iterable<int> cases) => [
    for (final (i, c) in cases.indexed) WeekPoint(2024 + i ~/ 52, 1 + i % 52, c),
  ];
  final seasonal = [for (var i = 0; i < 170; i++) 10 + i % 7 + (5 * math.sin(2 * math.pi * (i % 52 + 1) / 52)).round()];

  test('forecast: too few weeks gives none', () {
    expect(Forecast.of(points(List.filled(ForecastRules.minWeeks - 1, 3))), isNull);
  });

  test('forecast: the trained weights are the same as scikit-learn Ridge(alpha=1)', () {
    final weights = TrendModel.train(points(seasonal.take(120))).weights;
    for (final (i, w) in [1.576611, 0.201994, -4.036194, 5.812274, -0.904756].indexed) {
      expect(weights[i], closeTo(w, 1e-6));
    }
  });

  test('forecast: a season is learned, and a flat series uses the baseline', () {
    final up = Forecast.of(points([for (var i = 0; i < 170; i++) (40 + 30 * math.sin(2 * math.pi * i / 52)).round()]))!;
    expect(up.method, ForecastMethod.linearRegression);
    expect(up.maeModel, lessThan(up.maeBaseline / 2));
    final flat = Forecast.of(points(List.filled(170, 5)))!;
    expect(flat.method, ForecastMethod.movingAverage); // a tie
    expect(flat.isPossibleIncrease, isFalse);
    final none = Forecast.of(points(List.filled(170, 0)))!;
    expect(none.next, everyElement(0));
  });

  test('forecast: a rise within the usual error is not marked as a possible increase', () {
    Forecast f(double rise) => Forecast(
      testBaseline: const [],
      testModel: const [],
      maeBaseline: 2,
      maeModel: 1,
      usualError: 0.5,
      model: TrendModel.train(points(seasonal)),
      next: List.filled(ForecastRules.horizon, 10 + rise),
      recentAverage: 10,
    );
    expect(f(0.4).isPossibleIncrease, isFalse);
    expect(f(0.5).isPossibleIncrease, isFalse);
    expect(f(0.6).isPossibleIncrease, isTrue);
    expect(f(-3).isPossibleIncrease, isFalse);
  });

  test('forecast: the usual error compares the average of each test round', () {
    // Round 1: averages 2.5 and 3.5. Round 2: averages 4 and 2.
    expect(Forecast.averageError([1, 2, 3, 4, 4, 4, 4, 4], [2, 3, 4, 5, 0, 4, 0, 4]), closeTo(1.5, 1e-9));
  });

  test('forecast: the weeks kept for the test are not used in training', () {
    final changed = [...seasonal]..last = 500;
    final a = Forecast.of(points(seasonal))!, b = Forecast.of(points(changed))!;
    expect(a.testModel, b.testModel);
  });

  test('waiting times leave out emergencies, and no record is not zero', () {
    VisitRecord v(double? wait, {bool emergency = false}) => VisitRecord(
      date: DateTime(2026),
      serviceId: 'S',
      serviceName: 'S',
      isBooked: false,
      status: 'completed',
      isEmergency: emergency,
      steps: [StepRecord(stationId: 'ST1', status: 'completed', waitMin: wait)],
    );
    final f = DashboardFigures(
      [v(4), v(6), v(90, emergency: true), v(null)],
      const [StationInfo('ST1', 'A'), StationInfo('ST2', 'B')],
      DateTime(2026),
      DateTime(2026),
    );
    expect(f.averageWait, 5);
    expect(f.patients, 4);
    expect(f.stations[1].wait, isNull);
  });

  test('days add up to weeks, months and years, with empty ones as zero', () {
    final days = [(DateTime(2020, 12, 31), 2), (DateTime(2021, 1, 4), 3), (DateTime(2021, 3, 1), 5)];
    expect(Grain.month.total(days).map((d) => d.$2), [2, 3, 0, 5]);
    expect(Grain.year.total(days), [(DateTime(2020), 2), (DateTime(2021), 8)]);
    expect(Grain.week.total(days).first, (DateTime(2020, 12, 28), 2));
    expect(mondayOf(2026, 48), DateTime(2026, 11, 23));
    expect(thousands(67735), '67,735');
  });

  test('simulated figures are read as the database adds them up', () {
    final f = SimulatedFigures(
      {
        'patients': 3,
        'booked': 1,
        'total': 20.5,
        'wait': 4,
        'stations': [
          ['ST1', 3, 1.5, 3],
        ],
        'days': [
          ['2020-01-02', 1],
          ['2020-01-04', 2],
        ],
        'hours': [
          [8, 3],
        ],
        'by_service': [
          ['Dental', 3],
        ],
        'services': [
          ['S06', 'Dental'],
        ],
      },
      const [StationInfo('ST1', 'A'), StationInfo('ST2', 'B')],
      DateTime(2000),
      DateTime(2026),
    );
    expect(f.byDay.map((d) => d.$2), [1, 0, 2]);
    expect([f.walkIns, f.stations[0].served, f.stations[1].served], [2, 3, 0]);
    expect(f.stations[1].wait, isNull);
  });

  test('services by year add up', () {
    MonthCount m(int y, String s, int n) => MonthCount(y, 1, s, n, DateTime(y));
    expect(yearRows([m(2020, 'A', 1), m(2021, 'A', 2), m(2021, 'B', 5)], total: 'All'), [
      ['Service', 2020, 2021, 'All years'],
      ['All', 1, 7, 8],
      ['B', 0, 5, 5],
      ['A', 1, 2, 3],
    ]);
  });

  for (final width in [360.0, 1000.0, 1536.0]) {
    testWidgets('simulated years fit $width', (t) async {
      for (final route in [Routes.reports, Routes.reportsMap]) {
        await open(t, route, width);
        await t.tap(find.text('Pilot records').first);
        await t.pumpAndSettle();
        await t.tap(find.text('Built-in simulated sample').last);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: route);
        expect(find.text('All years'), findsWidgets);
        expect(find.byType(SimulatedNotice), findsOneWidget);
        if (route == Routes.reports) {
          expect(find.text('Compare the years'), findsOneWidget);
          await t.ensureVisible(find.widgetWithText(ChoiceChip, '2022'));
          await t.tap(find.widgetWithText(ChoiceChip, '2022'));
          await t.pumpAndSettle();
          expect(find.textContaining('patients in 2022'), findsOneWidget);
        }
      }
    });
  }

  test('small counts stay hidden', () {
    final t = BarangayTotal.of(const [
      BarangayCount('A', 'x', null),
      BarangayCount('B', 'x', 8),
      BarangayCount('B', 'y', null),
    ]);
    expect([t['A']!.label, t['B']!.label], ['few', '8+']);
  });

  test('csv quotes commas and keeps formulas as text', () {
    expect(
      toCsv([
        ['a,b', '=1', 2, null],
      ]),
      "\"a,b\",'=1,2,",
    );
  });

  for (final width in [360.0, 700.0, 1000.0, 1536.0]) {
    testWidgets('report pages fit $width', (t) async {
      for (final dark in [false, true]) {
        for (final route in [Routes.reports, Routes.reportsMap, Routes.reportsPrediction]) {
          await open(t, route, width, dark: dark);
          expect(t.takeException(), isNull, reason: route);
        }
      }
    });
  }

  testWidgets('map: choosing a barangay shows its services, and the table has every place', (t) async {
    await open(t, Routes.reportsMap, 1536);
    await t.tap(find.text('San Diego'));
    await t.pumpAndSettle();
    expect(find.text('Patients by service availed'), findsOneWidget);
    // The services take the list's place, so nothing below moves; the list comes back with one tap.
    expect(find.text('By barangay'), findsNothing);
    await t.tap(find.text('All barangays'));
    await t.pumpAndSettle();
    expect(find.text('By barangay'), findsOneWidget);
    await t.tap(find.text('Table'));
    await t.pumpAndSettle();
    expect(find.text('Outside Luisiana'), findsOneWidget);
    expect(find.text('Zone 8'), findsOneWidget);
  });

  testWidgets('empty pages say so', (t) async {
    await open(t, Routes.reports, 1536, source: const _Fake());
    expect(find.text('No records for this period'), findsOneWidget);
    await open(t, Routes.reportsMap, 1536, source: const _Fake());
    expect(find.text('No records for this period'), findsOneWidget);
    await open(t, Routes.reportsPrediction, 1536, source: const _Fake());
    expect(find.text('Not enough data; no prediction'), findsOneWidget);
  });

  testWidgets('possible trends: the trained model is shown and labeled simulated once', (t) async {
    await open(t, Routes.reportsPrediction, 1536);
    expect(find.text('What the model learned'), findsOneWidget);
    expect(find.byType(SimulatedDataLabel), findsOneWidget);
    // Cases are whole people; the error it is compared with is named for what it is.
    expect(find.textContaining(RegExp(r'Next 4 weeks: about \d+ cases? a week, \d+ in all')), findsOneWidget);
    expect(find.textContaining(RegExp(r'about \d+\.\d+ a week')), findsNothing);
    expect(find.textContaining('4-week average was usually off by'), findsOneWidget);
    expect(find.textContaining('standard deviation'), findsNothing);
  });

  testWidgets('dashboard: the station table shows every column', (t) async {
    await open(t, Routes.reports, 1440);
    // Today may have no sample records (a weekend): then look further back.
    if (find.text('Show the last 90 days').evaluate().isNotEmpty) {
      await t.tap(find.text('Show the last 90 days'));
      await t.pumpAndSettle();
    }
    final table = find.widgetWithText(DataTable, 'Not served');
    await t.ensureVisible(table);
    final panel = t.getRect(find.ancestor(of: table, matching: find.byType(SingleChildScrollView)).first);
    expect(t.getRect(find.text('Not served')).right, lessThanOrEqualTo(panel.right), reason: 'not cut off');
  });

  testWidgets('dashboard: opens on the last 30 days, like the map, so it is not empty on a weekend', (t) async {
    await open(t, Routes.reports, 1440);
    expect(find.text('Last 30 days'), findsWidgets);
    expect(find.text('No records for this period'), findsNothing);
  });

  testWidgets('map: only hidden counts is not the same as no records', (t) async {
    await open(t, Routes.reportsMap, 1536, source: const _Fake(counts: [BarangayCount('Zone 1', 'x', null)]));
    expect(find.text('Patients from 1 of 23 barangays, too few to count'), findsOneWidget);
  });
}
