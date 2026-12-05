import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/my_queue.dart';
import 'package:intakequeue_app/data/repositories/my_queue_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_my_queue_source.dart';
import 'package:intakequeue_app/features/patient/queue_status/queue_status_screen.dart';
import 'package:material_ui/material_ui.dart';

/// A real-looking source the test controls by hand.
class _Controlled implements MyQueueSource {
  final controller = StreamController<MyQueueSnapshot>.broadcast();

  @override
  bool get isSample => false;

  @override
  Stream<MyQueueSnapshot> watch() => controller.stream;
}

Widget _app(MyQueueSource source, {ThemeData? theme}) => MaterialApp.router(
  theme: theme ?? AppTheme.light,
  routerConfig: GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(body: QueueStatusScreen(source: source)),
      ),
      GoRoute(
        path: Routes.patientBook,
        builder: (context, state) => const Scaffold(body: Text('BOOK PAGE')),
      ),
    ],
  ),
);

Future<void> _show(
  WidgetTester tester,
  MyQueueSource source, {
  Size size = const Size(400, 900),
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(source, theme: theme));
  // The loading spinner never stops animating, so wait a moment instead of settling.
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _scenario(WidgetTester tester, SampleQueueScenario s, {Size size = const Size(400, 900)}) =>
    _show(tester, SampleMyQueueSource(scenario: s), size: size);

void main() {
  group('states', () {
    testWidgets('booked, not checked in', (tester) async {
      await _scenario(tester, SampleQueueScenario.booked);
      expect(find.text('Not checked in yet. Present IQ-000123 at the front desk when you arrive.'), findsOneWidget);
      expect(find.text('Booked'), findsOneWidget);
      expect(find.text('Check in at the front desk'), findsOneWidget);
    });

    testWidgets('waiting shows number, station, people ahead and the estimated turn', (tester) async {
      await _scenario(tester, SampleQueueScenario.waiting);
      expect(find.text('A-016'), findsOneWidget);
      expect(find.text('Go to Vital Signs'), findsOneWidget);
      expect(find.text('Station 1 of 4'), findsOneWidget);
      expect(find.text('Waiting'), findsOneWidget);
      expect(find.text('People ahead'), findsOneWidget);
      final peopleAhead = find.ancestor(of: find.text('People ahead'), matching: find.byType(Row)).first;
      expect(find.descendant(of: peopleAhead, matching: find.text('2')), findsOneWidget);
      // The booking estimate is the same time as the estimated turn here, so it is not shown twice.
      expect(find.text('Estimate when booked'), findsNothing);
      expect(find.text('Estimated turn'), findsOneWidget);
      expect(find.text('9:24 AM'), findsOneWidget);
    });

    testWidgets('called shows a strong alert to proceed to the station', (tester) async {
      await _scenario(tester, SampleQueueScenario.called);
      expect(find.text('Now serving: please proceed to Vital Signs.'), findsOneWidget);
      expect(find.text('Called'), findsOneWidget);
      final alert = tester.widget<Container>(
        find
            .ancestor(of: find.text('Now serving: please proceed to Vital Signs.'), matching: find.byType(Container))
            .first,
      );
      expect((alert.decoration as BoxDecoration).border!.top.width, 2, reason: 'strong alerts have a thick border');
    });

    testWidgets('in service', (tester) async {
      await _scenario(tester, SampleQueueScenario.inService);
      expect(find.text('You are being served.'), findsOneWidget);
      expect(find.text('In service'), findsOneWidget);
      expect(find.text('Station 2 of 4'), findsOneWidget);
    });

    testWidgets('skipped shows a strong alert to see the staff', (tester) async {
      await _scenario(tester, SampleQueueScenario.skipped);
      expect(find.text('Your number was skipped. Please see the station staff.'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
    });

    testWidgets('delayed shows the RHU message and the moved estimated turn', (tester) async {
      await _scenario(tester, SampleQueueScenario.delayed);
      expect(find.text('Power outage: the queue is delayed. Your estimated turn has moved.'), findsOneWidget);
      expect(find.text('9:55 AM'), findsOneWidget);
    });

    testWidgets('station paused: you keep your place, estimate not available', (tester) async {
      await _scenario(tester, SampleQueueScenario.paused);
      expect(find.text('This station is paused. You keep your place.'), findsOneWidget);
      expect(find.text('Not available'), findsOneWidget);
    });

    testWidgets('completed', (tester) async {
      await _scenario(tester, SampleQueueScenario.completed);
      expect(find.text('Visit completed. Thank you.'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('All 4 stations done'), findsOneWidget);
    });

    testWidgets('no visit today offers booking, and the button goes to the booking page', (tester) async {
      await _scenario(tester, SampleQueueScenario.none);
      expect(find.text('No visit today'), findsOneWidget);
      await tester.tap(find.text('Book an appointment'));
      await tester.pumpAndSettle();
      expect(find.text('BOOK PAGE'), findsOneWidget);
    });

    testWidgets('a priority number shows (P)', (tester) async {
      const card = MyQueueCard(
        personName: 'Ana',
        queueLabel: 'A-020',
        serviceName: 'Dental',
        stage: QueueStage.waiting,
        isPriority: true,
        stationName: 'Vital Signs',
        stepNumber: 1,
      );
      await _show(tester, _Fixed(const MyQueueSnapshot(cards: [card])));
      expect(find.text('Priority (P)'), findsOneWidget);
    });

    testWidgets('family: one ticket per person, labelled with the first name', (tester) async {
      await _scenario(tester, SampleQueueScenario.family, size: const Size(400, 2400));
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Mika'), findsOneWidget);
      expect(find.text('A-016'), findsOneWidget);
      expect(find.text('C-004'), findsOneWidget);
    });

    testWidgets('says it is sample data, and that it updates by itself', (tester) async {
      await _scenario(tester, SampleQueueScenario.waiting);
      expect(find.textContaining('Sample numbers'), findsOneWidget);
      expect(find.text('Updates by itself. Estimates can change.'), findsOneWidget);
    });
  });

  group('live updates', () {
    testWidgets('shows Live, then Reconnecting after an error while keeping the last number', (tester) async {
      final source = _Controlled();
      await _show(tester, source);
      expect(find.text('Connecting to your queue…'), findsOneWidget);

      source.controller.add(SampleMyQueueSource(scenario: SampleQueueScenario.called).snapshot);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Live · last update'), findsOneWidget);
      expect(find.text('A-016'), findsOneWidget);

      source.controller.addError('connection lost');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Reconnecting · last update'), findsOneWidget);
      expect(find.text('A-016'), findsOneWidget, reason: 'the last numbers stay on screen');

      source.controller.add(SampleMyQueueSource(scenario: SampleQueueScenario.inService).snapshot);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Live · last update'), findsOneWidget);
      expect(find.text('You are being served.'), findsOneWidget);
    });
  });

  group('layout', () {
    for (final scenario in SampleQueueScenario.values) {
      testWidgets('${scenario.name}: no overflow at 360 px (bottom nav)', (tester) async {
        await _scenario(tester, scenario, size: const Size(360, 800));
        expect(tester.takeException(), isNull);
      });
      testWidgets('${scenario.name}: no overflow at 1000 px (side rail)', (tester) async {
        await _scenario(tester, scenario, size: const Size(1000, 900));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('dark mode renders every state', (tester) async {
      for (final s in SampleQueueScenario.values) {
        await _show(
          tester,
          SampleMyQueueSource(scenario: s),
          theme: AppTheme.dark,
          size: const Size(390, 900),
        );
        expect(tester.takeException(), isNull, reason: s.name);
      }
    });

    testWidgets('tap target of the booking button is at least 48 px', (tester) async {
      await _scenario(tester, SampleQueueScenario.none);
      expect(tester.getSize(find.byType(FilledButton)).height, greaterThanOrEqualTo(48));
    });
  });

  group('rows from the database', () {
    // Rows shaped like the real views and tables. Patient 1 is the account holder, 2 a child, 99 someone else.
    final patients = [
      {'id': 2, 'first_name': 'Mika', 'relationship_to_holder': 'child'},
      {'id': 1, 'first_name': 'Ana', 'relationship_to_holder': 'self'},
    ];
    const stations = {
      'ST1': 'Vital Signs',
      'ST2': 'PhilHealth and Assessment',
      'ST3': 'Consultation',
      'ST4': 'Pharmacy',
    };
    Map<String, dynamic> step(int visit, String station, int order, String status) => {
      'visit_id': visit,
      'station_id': station,
      'step_order': order,
      'status': status,
    };
    final route = [
      step(10, 'ST1', 1, 'completed'),
      step(10, 'ST2', 2, 'waiting'),
      step(10, 'ST3', 3, 'pending'),
      step(10, 'ST4', 4, 'pending'),
    ];

    MyQueueSnapshot build({
      List<Map<String, dynamic>>? status,
      List<Map<String, dynamic>> estimates = const [],
      List<Map<String, dynamic>> steps = const [],
      List<Map<String, dynamic>> appointments = const [],
    }) => MyQueueSnapshot.fromRows(
      patients: patients,
      status: status ?? const [],
      estimates: estimates,
      visits: [
        {
          'id': 10,
          'is_priority': true,
          'initial_service': {'name': 'General Medicine / Consultation'},
        },
        {
          'id': 11,
          'is_priority': false,
          'initial_service': {'name': 'Immunization of Babies'},
        },
      ],
      steps: steps,
      appointments: appointments,
      stationNames: stations,
      serviceRoutes: {
        'S01': ['ST1', 'ST2', 'ST3', 'ST4'],
      },
    );

    Map<String, dynamic> row(
      int patient,
      int visit,
      String label,
      String visitStatus,
      String? station,
      String? stepStatus, {
      bool paused = false,
      int? ahead,
    }) => {
      'patient_id': patient,
      'visit_id': visit,
      'queue_label': label,
      'visit_status': visitStatus,
      'station_id': station,
      'station_name': station == null ? null : stations[station],
      'is_paused': paused,
      'step_status': stepStatus,
      'patients_ahead': ahead,
    };

    test('waiting: station, step n of N, priority, and the estimate from my_queue_estimates', () {
      final snapshot = build(
        status: [row(1, 10, 'A-016', 'active', 'ST2', 'waiting', ahead: 5)],
        steps: route,
        estimates: [
          {
            'patient_id': 1,
            'queue_label': 'A-016',
            'status': 'waiting',
            'station_id': 'ST2',
            'people_ahead': 3,
            'booked_for': '2026-12-02T01:24:00Z',
            'estimated_turn': '2026-12-02T01:55:00Z',
            'message': null,
          },
        ],
      );
      final card = snapshot.cards.single;
      expect(card.stage, QueueStage.waiting);
      expect(card.stationName, 'PhilHealth and Assessment');
      expect(card.stepNumber, 2);
      expect(card.stops.length, 4);
      expect(card.stops.first.done, isTrue);
      expect(card.isPriority, isTrue);
      expect(card.peopleAhead, 3, reason: 'the estimate counts by minutes of service, so it wins over the plain count');
      expect(card.bookedFor, DateTime.utc(2026, 12, 2, 9, 24), reason: 'shown in Philippine time (UTC+8)');
      expect(card.estimatedTurn, DateTime.utc(2026, 12, 2, 9, 55));
    });

    test('called and in service come from step_status', () {
      expect(
        build(status: [row(1, 10, 'A-016', 'active', 'ST2', 'called')], steps: route).cards.single.stage,
        QueueStage.called,
      );
      expect(
        build(status: [row(1, 10, 'A-016', 'active', 'ST2', 'in_service')], steps: route).cards.single.stage,
        QueueStage.inService,
      );
    });

    test('skipped: the view has no open step, so the skipped queue_entries row is used', () {
      final snapshot = build(
        status: [row(1, 10, 'A-016', 'active', null, null)],
        steps: [step(10, 'ST1', 1, 'completed'), step(10, 'ST2', 2, 'skipped'), step(10, 'ST3', 3, 'pending')],
      );
      final card = snapshot.cards.single;
      expect(card.stage, QueueStage.skipped);
      expect(card.stationName, 'PhilHealth and Assessment');
    });

    test('completed', () {
      final snapshot = build(
        status: [row(1, 10, 'A-016', 'completed', null, null)],
        steps: [step(10, 'ST1', 1, 'completed'), step(10, 'ST2', 2, 'completed'), step(10, 'ST3', 3, 'not_needed')],
      );
      final card = snapshot.cards.single;
      expect(card.stage, QueueStage.completed);
      expect(card.stops.length, 2, reason: 'a step closed as not needed is not a station the patient walked through');
      expect(card.stationName, isNull);
    });

    test('delayed: the disruption message comes through; paused: the station flag', () {
      final delayed = build(
        status: [row(1, 10, 'A-016', 'active', 'ST2', 'waiting')],
        steps: route,
        estimates: [
          {
            'patient_id': 1,
            'queue_label': 'A-016',
            'status': 'waiting',
            'station_id': 'ST2',
            'people_ahead': 1,
            'booked_for': null,
            'estimated_turn': null,
            'message': 'Power outage',
          },
        ],
      );
      expect(delayed.cards.single.isDelayed, isTrue);
      expect(delayed.cards.single.estimatedTurn, isNull);
      final paused = build(status: [row(1, 10, 'A-016', 'active', 'ST2', 'waiting', paused: true)], steps: route);
      expect(paused.cards.single.isPaused, isTrue);
    });

    test('booked, not checked in: reference number, first station of the service route and the estimate', () {
      final snapshot = build(
        appointments: [
          {
            'reference_no': 'IQ-000123',
            'patient_id': 1,
            'queue_label': 'A-016',
            'service_id': 'S01',
            'service': {'name': 'General Medicine / Consultation'},
          },
        ],
        estimates: [
          {
            'patient_id': 1,
            'queue_label': 'A-016',
            'status': 'booked',
            'station_id': 'ST1',
            'people_ahead': 2,
            'booked_for': '2026-12-02T01:24:00Z',
            'estimated_turn': '2026-12-02T01:24:00Z',
            'message': null,
          },
        ],
      );
      final card = snapshot.cards.single;
      expect(card.stage, QueueStage.booked);
      expect(card.referenceNo, 'IQ-000123');
      expect(card.stationName, 'Vital Signs');
      expect(card.stops.length, 4);
    });

    test('family: the account holder comes first, then family members', () {
      final snapshot = build(
        status: [row(2, 11, 'C-004', 'active', 'ST1', 'called'), row(1, 10, 'A-016', 'active', 'ST2', 'waiting')],
        steps: route,
      );
      expect(snapshot.cards.map((c) => c.personName), ['Ana', 'Mika']);
    });

    test('a row for a patient who is not in the account never becomes a card', () {
      final snapshot = build(
        status: [row(99, 12, 'B-009', 'active', 'ST1', 'called'), row(1, 10, 'A-016', 'active', 'ST2', 'waiting')],
        steps: route,
      );
      expect(snapshot.cards.map((c) => c.queueLabel), ['A-016']);
    });

    test('left, referred and cancelled visits show no ticket', () {
      for (final s in ['left', 'referred', 'incomplete', 'cancelled']) {
        expect(
          build(status: [row(1, 10, 'A-016', s, null, null)], steps: route).cards,
          isEmpty,
          reason: s,
        );
      }
    });

    test('nothing today gives no cards', () {
      expect(build().cards, isEmpty);
    });
  });
}

class _Fixed implements MyQueueSource {
  const _Fixed(this.snapshot);

  final MyQueueSnapshot snapshot;

  @override
  bool get isSample => false;

  @override
  Stream<MyQueueSnapshot> watch() => Stream.value(snapshot);
}
