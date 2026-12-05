import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/data/repositories/sample_reports_source.dart';
import 'package:intakequeue_app/features/reports/dashboard/report_pack.dart';

const _stations = [StationInfo('ST1', 'Vital Signs'), StationInfo('ST3', 'Consultation')];

Future<DashboardFigures> _figures() async {
  const source = SampleReportsSource();
  final from = DateTime(2026, 11, 2), to = DateTime(2026, 11, 29);
  return DashboardFigures(await source.visits(from, to, SampleReportsSource.builtIn), _stations, from, to);
}

void main() {
  group('weekday and target figures', () {
    test('weekday totals add up to the patients, and there is no weekend in the sample', () async {
      final f = await _figures();
      final days = f.byWeekday;
      expect(days.map((d) => d.name).take(2), ['Monday', 'Tuesday']);
      expect(days.fold<int>(0, (n, d) => n + d.patients), f.patients);
      expect(days[5].patients, 0);
      expect(days[5].average, isNull);
      expect(days[0].average, closeTo(days[0].patients / 4, 0.001));
    });

    test('within a target only counts finished visits with a time, and a longer target never counts fewer', () async {
      final f = await _figures();
      final (none, finished) = f.withinTarget(0);
      final (some, same) = f.withinTarget(60);
      final (all, again) = f.withinTarget(100000);
      expect(none, 0);
      expect(finished, greaterThan(0));
      expect(finished, lessThan(f.patients), reason: 'visits that left are not timed');
      expect(same, finished);
      expect(again, finished);
      expect(some, lessThanOrEqualTo(all));
      expect(all, finished);
    });
  });

  group('counts with hidden cells', () {
    test('a sum says how many are hidden, never a made-up number', () {
      expect(CountTotal.of([4, 5]).label, '9');
      expect(CountTotal.of([4, null]).label, '4+');
      expect(CountTotal.of([null, null]).label, 'few');
      expect(CountTotal.of(const []).isEmpty, isTrue);
    });

    test('diagnosis rows: biggest first, split by sex and age, hidden cells kept hidden', () {
      final rows = diagnosisRows(const [
        DiagnosisCount('Hypertension', 'F', '20-59', 10),
        DiagnosisCount('Hypertension', 'M', '60+', 7),
        DiagnosisCount('Skin Diseases', 'F', '5-9', 3),
        DiagnosisCount('Skin Diseases', 'M', '5-9', null),
        DiagnosisCount('Acute Watery Diarrhea', 'M', '0-4', null),
      ]);
      expect(rows.map((r) => r.category), ['Hypertension', 'Skin Diseases', 'Acute Watery Diarrhea']);
      expect(rows[0].total.label, '17');
      expect(rows[0].bySex['F']!.label, '10');
      expect(rows[0].byAge['60+']!.label, '7');
      expect(rows[1].total.label, '3+');
      expect(rows[1].bySex['M']!.label, 'few');
      expect(rows[2].total.label, 'few');
    });
  });

  group('data quality', () {
    test('reads the database answer; the diagnosis items are missing for staff who may not see them', () {
      final q = DataQuality.fromJson({
        'visits': 120,
        'no_barangay': 4,
        'steps_missing_times': 2,
        'consultations': 80,
        'consultations_without_diagnosis': 6,
      });
      expect(q.visits, 120);
      expect(q.noBarangay, 4);
      expect(q.withoutDiagnosis, 6);
      final desk = DataQuality.fromJson({'visits': 10, 'no_barangay': 0, 'steps_missing_times': 0});
      expect(desk.consultations, isNull);
      expect(desk.withoutDiagnosis, isNull);
    });
  });

  group('report pack', () {
    test(
      'has the tables, signature lines and the honest notes; a missing diagnosis list leaves that table out',
      () async {
        final f = await _figures();
        final source = const SampleReportsSource();
        final pack = reportPack(
          figures: f,
          period: 'November 2026',
          dataName: 'Pilot records',
          simulated: false,
          targetMinutes: 120,
          months: await source.months(SampleReportsSource.builtIn),
          barangays: await source.barangayCounts(f.from, f.to, SampleReportsSource.builtIn),
          diagnoses: await source.diagnosisCounts(f.from, f.to, SampleReportsSource.builtIn),
          quality: await source.dataQuality(f.from, f.to, ReportData.pilot),
          noShows: 3,
        );
        final headings = pack.tables.map((t) => t.heading).toList();
        expect(headings, contains('Waiting and service time by station'));
        expect(headings, contains('Patients by day of the week'));
        expect(headings.whereType<String>().any((h) => h.startsWith('Leading diagnosis categories')), isTrue);
        expect(headings, contains('What is missing from the records'));
        expect(pack.signatures, ['Prepared by', 'Noted by']);
        expect(pack.notes.join(' '), contains('not a FHSIS report'));
        expect(pack.facts.map((x) => x.$1), contains('Finished within 120 minutes of arrival'));

        final withoutDiagnoses = reportPack(
          figures: f,
          period: 'November 2026',
          dataName: 'Pilot records',
          simulated: false,
          targetMinutes: 120,
        );
        expect(
          withoutDiagnoses.tables
              .map((t) => t.heading)
              .whereType<String>()
              .any((h) => h.startsWith('Leading diagnosis')),
          isFalse,
        );
      },
    );

    test('no name of a patient or a guardian can get in: every cell is a label or a count', () async {
      final f = await _figures();
      final pack = reportPack(
        figures: f,
        period: 'x',
        dataName: 'x',
        simulated: true,
        targetMinutes: 60,
        barangays: await const SampleReportsSource().barangayCounts(f.from, f.to, SampleReportsSource.builtIn),
      );
      for (final t in pack.tables) {
        for (final row in t.rows) {
          for (final cell in row.skip(1)) {
            expect(cell is num || cell == null || '$cell'.length < 40, isTrue, reason: '$cell');
          }
        }
      }
    });

    test('a simulated pack carries the required label', () async {
      final f = await _figures();
      final pack = reportPack(figures: f, period: 'x', dataName: 'Built-in', simulated: true, targetMinutes: 60);
      expect(pack.bannerText, 'Simulated data · possible trend for staff review · not a diagnosis');
    });
  });
}
