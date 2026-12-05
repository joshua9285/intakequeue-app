import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:intakequeue_app/features/reports/widgets/report_export.dart';
import 'package:intakequeue_app/features/reports/widgets/report_page.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// The sample numbers, remembering who each request asked for and what was exported.
class _Asking extends SampleReportsSource {
  _Asking();
  final asked = <ReportWho>[];
  final loggedFilters = <Map<String, Object?>>[];

  @override
  Future<List<VisitRecord>> visits(DateTime from, DateTime to, ReportData data, {ReportWho who = ReportWho.everyone}) {
    asked.add(who);
    return super.visits(from, to, data, who: who);
  }

  @override
  Future<List<BarangayCount>> barangayCounts(
    DateTime from,
    DateTime to,
    ReportData data, {
    ReportWho who = ReportWho.everyone,
  }) {
    asked.add(who);
    return super.barangayCounts(from, to, data, who: who);
  }

  @override
  Future<void> logExport(
    String reportType, {
    DateTime? from,
    DateTime? to,
    required bool simulated,
    String format = 'csv',
    Map<String, Object?> filters = const {},
  }) async => loggedFilters.add(filters);
}

Future<void> _open(WidgetTester t, String route, _Asking source) async {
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
    await t.tap(find.widgetWithText(DropdownMenuFormField<(Period, int)>, 'Period'));
    await t.pumpAndSettle();
    await t.tap(find.text('Last 30 days').last);
    await t.pumpAndSettle();
  }
}

Future<void> _choose(WidgetTester t, String label, String option) async {
  await t.tap(find.widgetWithText(DropdownMenuFormField<String>, label));
  await t.pumpAndSettle();
  await t.tap(find.text(option).last);
  await t.pumpAndSettle();
}

void main() {
  tearDown(() => debugCsvSaver = null);

  group('ReportWho', () {
    test('everyone sends nothing; a choice sends only what is chosen', () {
      expect(ReportWho.everyone.params, isEmpty);
      expect(ReportWho.everyone.isEveryone, isTrue);
      expect(const ReportWho(sex: PatientSex.male).params, {'p_sex': 'M'});
      expect(const ReportWho(ageGroup: AgeGroup.senior).params, {'p_age_group': '60+'});
      expect(const ReportWho(sex: PatientSex.female, ageGroup: AgeGroup.adolescent).params, {
        'p_sex': 'F',
        'p_age_group': '10-19',
      });
    });

    test('it reads in plain words and can be changed one part at a time', () {
      expect(ReportWho.everyone.label, 'Everyone');
      const who = ReportWho(sex: PatientSex.female, ageGroup: AgeGroup.senior);
      expect(who.label, 'Female, 60 years and over');
      expect(who.copyWith(sex: null), const ReportWho(ageGroup: AgeGroup.senior));
      expect(who.copyWith(ageGroup: AgeGroup.baby), const ReportWho(sex: PatientSex.female, ageGroup: AgeGroup.baby));
      expect(who.copyWith(), who);
    });

    test('the codes are the ones the database checks', () {
      expect([for (final a in AgeGroup.values) a.code], ['0-4', '5-9', '10-19', '20-59', '60+']);
      expect([for (final s in PatientSex.values) s.code], ['F', 'M']);
    });
  });

  group('the sample source (made-up numbers)', () {
    final from = DateTime(2026, 11, 2), to = DateTime(2026, 11, 27);
    const source = SampleReportsSource();

    test('the groups add up to everyone, none is counted twice', () async {
      final all = (await source.visits(from, to, ReportData.pilot)).length;
      expect(all, greaterThan(100));
      var bySex = 0, byAge = 0;
      for (final s in PatientSex.values) {
        bySex += (await source.visits(from, to, ReportData.pilot, who: ReportWho(sex: s))).length;
      }
      for (final a in AgeGroup.values) {
        byAge += (await source.visits(from, to, ReportData.pilot, who: ReportWho(ageGroup: a))).length;
      }
      expect(bySex, all);
      expect(byAge, all);
      final both = (await source.visits(
        from,
        to,
        ReportData.pilot,
        who: const ReportWho(sex: PatientSex.male, ageGroup: AgeGroup.adult),
      )).length;
      expect(both, lessThan(all));
    });

    test('the map gets fewer patients when a group is chosen', () async {
      int total(List<BarangayCount> c) => c.fold(0, (n, x) => n + (x.patients ?? 0));
      final all = total(await source.barangayCounts(from, to, ReportData.pilot));
      final seniors = total(
        await source.barangayCounts(from, to, ReportData.pilot, who: const ReportWho(ageGroup: AgeGroup.senior)),
      );
      expect(seniors, lessThan(all));
      expect(seniors, greaterThan(0));
    });
  });

  group('the screens', () {
    testWidgets('dashboard: choosing a group loads the numbers again for that group, and the export says so', (
      t,
    ) async {
      final source = _Asking();
      List<List<Object?>>? rows;
      debugCsvSaver = (_, r) {
        rows = r;
        return true;
      };
      await _open(t, Routes.reports, source);
      expect(source.asked.every((w) => w.isEveryone), isTrue);
      final before = source.asked.length;

      await _choose(t, 'Sex', 'Female');
      await _choose(t, 'Age group', '60 years and over');
      expect(source.asked.length, greaterThan(before));
      expect(source.asked.last, const ReportWho(sex: PatientSex.female, ageGroup: AgeGroup.senior));

      await t.tap(find.widgetWithText(OutlinedButton, 'Export CSV'));
      await t.pumpAndSettle();
      expect(rows, contains(orderedEquals(['Sex', 'Female'])));
      expect(rows, contains(orderedEquals(['Age group', '60 years and over'])));
      expect(
        rows!.any((r) => r.firstOrNull == 'No-show bookings'),
        isFalse,
        reason: 'bookings have no age or sex here',
      );
      expect(source.loggedFilters.single, {'sex': 'F', 'age_group': '60+'});
    });

    testWidgets('dashboard: Everyone again logs no filter', (t) async {
      final source = _Asking();
      debugCsvSaver = (_, _) => true;
      await _open(t, Routes.reports, source);
      await t.tap(find.widgetWithText(OutlinedButton, 'Export CSV'));
      await t.pumpAndSettle();
      expect(source.loggedFilters.single, isEmpty);
    });

    testWidgets('map: choosing a group asks for that group, and says it on screen and in the file', (t) async {
      final source = _Asking();
      List<List<Object?>>? rows;
      debugCsvSaver = (_, r) {
        rows = r;
        return true;
      };
      await _open(t, Routes.reportsMap, source);
      await _choose(t, 'Sex', 'Male');
      expect(source.asked.last, const ReportWho(sex: PatientSex.male));
      expect(find.textContaining('Male.'), findsWidgets);

      await t.tap(find.widgetWithText(OutlinedButton, 'Export CSV'));
      await t.pumpAndSettle();
      expect(rows, contains(orderedEquals(['Sex', 'Male'])));
      expect(rows, contains(orderedEquals(['Age group', 'All ages'])));
      expect(source.loggedFilters.single, {'sex': 'M', 'age_group': null});
    });
  });
}
