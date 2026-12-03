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
import 'package:intakequeue_app/features/reports/widgets/save_csv.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Nothing recorded, or only the given barangay counts.
class _Fake extends SampleReportsSource {
  const _Fake({this.counts = const []});
  final List<BarangayCount> counts;
  @override
  Future<List<VisitRecord>> visits(DateTime from, DateTime to, ReportData data) async => [];
  @override
  Future<List<BarangayCount>> barangayCounts(DateTime from, DateTime to, ReportData data) async => counts;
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
  final seasonal = [for (var i = 0; i < 120; i++) 10 + i % 7 + (5 * math.sin(2 * math.pi * (i % 52 + 1) / 52)).round()];

  test('forecast: too few weeks gives none', () {
    expect(Forecast.of(points(List.filled(ForecastRules.minWeeks - 1, 3))), isNull);
  });

  test('forecast: the trained weights are the same as scikit-learn Ridge(alpha=1)', () {
    final weights = TrendModel.train(points(seasonal)).weights;
    for (final (i, w) in [1.576611, 0.201994, -4.036194, 5.812274, -0.904756].indexed) {
      expect(weights[i], closeTo(w, 1e-6));
    }
  });

  test('forecast: a season is learned, and a flat series uses the baseline', () {
    final up = Forecast.of(points([for (var i = 0; i < 130; i++) (40 + 30 * math.sin(2 * math.pi * i / 52)).round()]))!;
    expect(up.method, ForecastMethod.linearRegression);
    expect(up.maeModel, lessThan(up.maeBaseline / 2));
    final flat = Forecast.of(points(List.filled(120, 5)))!;
    expect(flat.method, ForecastMethod.movingAverage); // a tie
    expect(flat.isPossibleIncrease, isFalse);
    final none = Forecast.of(points(List.filled(120, 0)))!;
    expect(none.next, everyElement(0));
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
  });

  testWidgets('map: only hidden counts is not the same as no records', (t) async {
    await open(t, Routes.reportsMap, 1536, source: const _Fake(counts: [BarangayCount('Zone 1', 'x', null)]));
    expect(find.text('Patients from 1 of 23 barangays, too few to count'), findsOneWidget);
  });
}
