import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/models/reports.dart';
import 'package:intakequeue_app/features/reports/dashboard/pilot_summary.dart';

VisitRecord _visit({
  String status = 'completed',
  bool booked = true,
  bool emergency = false,
  bool outage = false,
  String service = 'Consultation',
  double? total = 40,
  List<StepRecord> steps = const [],
}) => VisitRecord(
  date: DateTime(2026, 12, 1),
  serviceId: service,
  serviceName: service,
  isBooked: booked,
  status: status,
  steps: steps,
  totalMin: total,
  isEmergency: emergency,
  isOutage: outage,
);

StepRecord _step(String station, {String status = 'completed', double? wait, double? service}) =>
    StepRecord(stationId: station, status: status, waitMin: wait, serviceMin: service);

Object? _fact(List<(String, Object?)> facts, String label) => facts.firstWhere((f) => f.$1 == label).$2;

void main() {
  const stations = [StationInfo('ST1', 'Vital Signs'), StationInfo('ST3', 'Consultation')];
  final from = DateTime(2026, 12, 1), to = DateTime(2026, 12, 7);

  DashboardFigures figures(List<VisitRecord> visits) => DashboardFigures(visits, stations, from, to);

  group('pilot summary on real data', () {
    final visits = [
      _visit(steps: [_step('ST1', wait: 4, service: 2), _step('ST3', wait: 20, service: 10)], total: 50),
      _visit(booked: false, steps: [_step('ST1', wait: 8, service: 4), _step('ST3', status: 'skipped')], total: 30),
      // Not timed: an emergency and a visit written in after an outage stay out of every average.
      _visit(emergency: true, booked: false, steps: [_step('ST1', wait: 99, service: 99)], total: 99),
      _visit(outage: true, status: 'completed', steps: [_step('ST1', wait: 77, service: 77)], total: 77),
      _visit(status: 'left', steps: [_step('ST1', status: 'waiting')], total: null),
    ];
    final doc = pilotSummary(
      figures: figures(visits),
      period: 'Last 7 days',
      dataName: 'RHU Luisiana',
      simulated: false,
      noShows: 3,
      outages: const OutageSummary(count: 2, minutes: 95),
    );

    test('counts the visits and says how they came', () {
      expect(_fact(doc.facts, 'Patients (visits)'), 5);
      expect(_fact(doc.facts, 'Completed visits'), 4);
      expect(_fact(doc.facts, 'Booked'), 3);
      expect(_fact(doc.facts, 'Walk-in'), 2);
    });

    test('waiting time leaves out emergencies and outage records', () {
      expect(_fact(doc.facts, 'Average wait in the queue (min)'), isNotNull);
      final wait = double.parse(_fact(doc.facts, 'Average wait in the queue (min)')! as String);
      expect(wait, lessThan(30), reason: 'a 99 or 77 minute wait would push it far above');
      expect(_fact(doc.facts, 'Average total time at the RHU (min)'), '40.0');
    });

    test('says what did not go through the line, and the downtime', () {
      expect(_fact(doc.facts, 'Booked patients who did not come (no-show)'), 3);
      expect(_fact(doc.facts, 'Skipped or not served at a station'), 1);
      expect(_fact(doc.facts, 'Emergencies (not timed)'), 1);
      expect(_fact(doc.facts, 'Visits written in after an outage (not timed)'), 1);
      expect(_fact(doc.facts, 'Times the system was down'), 2);
      expect(_fact(doc.facts, 'Minutes worked on paper'), 95);
    });

    test('an outage that is still open is said so', () {
      final open = pilotSummary(
        figures: figures(visits),
        period: 'p',
        dataName: 'd',
        simulated: false,
        outages: const OutageSummary(count: 1, minutes: 12, stillOpen: true),
      );
      expect(_fact(open.facts, 'Minutes worked on paper'), '12 (an outage is still open)');
    });

    test('one row a station, in the order given', () {
      final table = doc.tables.first;
      expect([for (final r in table.rows) r.first], ['Vital Signs', 'Consultation']);
      expect(table.rows.first[1], 4, reason: 'four visits completed Vital Signs; untimed ones are still served');
    });

    test('says the survey is not part of it, and is not simulated', () {
      expect(doc.notes.last, contains('collected separately'));
      expect(doc.simulated, isFalse);
    });
  });

  group('pilot summary on a simulated dataset', () {
    test('leaves out the lines a simulated dataset cannot know instead of showing zero', () {
      final doc = pilotSummary(figures: figures([_visit()]), period: 'p', dataName: 'Years', simulated: true);
      final labels = [for (final f in doc.facts) f.$1];
      expect(labels, isNot(contains('Completed visits')));
      expect(labels, isNot(contains('Emergencies (not timed)')));
      expect(labels, isNot(contains('Times the system was down')));
      expect(labels, isNot(contains('Booked patients who did not come (no-show)')), reason: 'no figure was given');
      expect(doc.simulated, isTrue);
    });
  });

  test('only the busiest services are listed, and the heading says how many there are', () {
    final visits = [
      for (var i = 0; i < 14; i++)
        for (var n = 0; n <= i; n++) _visit(service: 'Service $i'),
    ];
    final doc = pilotSummary(figures: figures(visits), period: 'p', dataName: 'd', simulated: false);
    final table = doc.tables.last;
    expect(table.rows.length, pilotSummaryServices);
    expect(table.heading, 'Services availed (the 10 busiest of 14)');
    expect(table.rows.first.first, 'Service 13');
  });

  test('few services: all are listed with a plain heading', () {
    final doc = pilotSummary(figures: figures([_visit(), _visit(service: 'Dental')]), period: 'p', dataName: 'd', simulated: false);
    expect(doc.tables.last.heading, 'Services availed');
    expect(doc.tables.last.rows.length, 2);
  });
}
