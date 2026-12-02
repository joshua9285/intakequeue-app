import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/sample_station_queue_source.dart';
import 'package:intakequeue_app/features/staff/queue/station_queue_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Only some stations are workable, like a health worker with one assignment.
class _Assigned extends SampleStationQueueSource {
  _Assigned(this.ids);
  final Set<String> ids;

  @override
  Future<Set<String>?> myStationIds() async => ids;
}

Widget _app(SampleStationQueueSource source, {String? station, StaffRole role = StaffRole.desk}) => SessionScope(
  session: FakeSession(staffSession(role)),
  child: MaterialApp(
    theme: AppTheme.light,
    home: Scaffold(
      body: StationQueueScreen(source: source, stationId: station),
    ),
  ),
);

void main() {
  group('queue rules (same as the database)', () {
    test('call next takes the priority lane first, then place in line', () async {
      final source = SampleStationQueueSource();
      // ST1 starts with A-014 in service; A-015 is the priority number, then E-003, A-016 ...
      await source.completeStep((await source.queue('ST1')).current!.entryId);
      expect(await source.callNext('ST1'), isTrue);
      expect((await source.queue('ST1')).current!.queueLabel, 'A-015');
      await source.skip((await source.queue('ST1')).current!.entryId);
      await source.callNext('ST1');
      expect((await source.queue('ST1')).current!.queueLabel, 'E-003');
    });

    test('a finished step moves the same number to the next station of its route', () async {
      final source = SampleStationQueueSource();
      final first = (await source.queue('ST1')).current!;
      await source.completeStep(first.entryId);
      final atStation2 = (await source.queue('ST2')).entries.map((e) => e.queueLabel);
      expect(atStation2, contains(first.queueLabel));
      expect((await source.queue('ST1')).entries.map((e) => e.queueLabel), isNot(contains(first.queueLabel)));
    });

    test('recall stops at the recall limit', () async {
      final source = SampleStationQueueSource();
      final called = (await source.queue('ST2')).current!;
      for (var i = 0; i < SampleStationQueueSource.recallLimit; i++) {
        await source.recall(called.entryId);
      }
      expect(() => source.recall(called.entryId), throwsA(isA<QueueActionException>()));
    });

    test('an unknown station is refused', () async {
      final source = SampleStationQueueSource();

      expect(() => source.queue('NOPE'), throwsA(isA<QueueActionException>()));
    });

    test('transfer keeps the queue number and puts it in line at the other station', () async {
      final source = SampleStationQueueSource();
      final waiting = (await source.queue('ST1')).waiting.last;
      await source.transfer(waiting.entryId, 'ST3', reason: 'Wrong station');
      expect((await source.queue('ST3')).waiting.map((e) => e.queueLabel), contains(waiting.queueLabel));
    });

    test('put back returns a skipped number to the waiting list', () async {
      final source = SampleStationQueueSource();
      final skipped = (await source.queue('ST3')).skipped.single;
      await source.putBack(skipped.entryId, reason: 'Skipped by mistake');
      expect((await source.queue('ST3')).skipped, isEmpty);
      expect((await source.queue('ST3')).waiting.map((e) => e.queueLabel), contains(skipped.queueLabel));
    });
  });

  group('station queue screen', () {
    testWidgets('lists every station, not just one', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(SampleStationQueueSource()));
      await tester.pumpAndSettle();
      for (final name in ['Vital Signs', 'PhilHealth and Assessment', 'Consultation', 'Pharmacy']) {
        expect(find.text(name), findsWidgets, reason: '$name should be on the station picker');
      }
      expect(find.textContaining('waiting'), findsWidgets);
    });

    testWidgets('shows the service of each waiting number and filters by service', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST1'));
      await tester.pumpAndSettle();
      expect(find.text('Prenatal and Postnatal Check-up'), findsOneWidget);
      expect(find.text('Dental'), findsOneWidget);
      await tester.tap(find.textContaining('F (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Prenatal and Postnatal Check-up'), findsNothing);
      expect(find.text('Dental'), findsWidgets);
    });

    testWidgets('call next, then start service and complete the step', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final source = SampleStationQueueSource();
      // Clear ST1 so nobody is being served.
      await source.completeStep((await source.queue('ST1')).current!.entryId);
      await tester.pumpWidget(_app(source, station: 'ST1'));
      await tester.pumpAndSettle();
      expect(find.text('No one yet'), findsOneWidget);
      await tester.tap(find.text('Call next'));
      await tester.pumpAndSettle();
      expect(find.text('Now calling'), findsOneWidget);
      expect(find.text('A-015'), findsWidgets);
      await tester.tap(find.text('Patient is here: start service'));
      await tester.pumpAndSettle();
      expect(find.text('In service'), findsWidgets);
      await tester.tap(find.text('Complete this step'));
      await tester.pumpAndSettle();
      expect(find.text('No one yet'), findsOneWidget);
    });

    testWidgets('skipping asks first and the skipped number can be put back', (tester) async {
      tester.view.physicalSize = const Size(1400, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.text('Skip B-007?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Skip'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Skipped (1)'), findsOneWidget);
      await tester.tap(find.text('Put back in queue'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Patient was in the restroom');
      await tester.tap(find.widgetWithText(FilledButton, 'Put back'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Skipped (0)'), findsOneWidget);
    });

    testWidgets('a health worker is view only at a station they are not assigned to', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(_Assigned({'ST3'}), station: 'ST1', role: StaffRole.healthWorker));
      await tester.pumpAndSettle();
      // Asked for ST1 but may only work ST3: still opens ST1 to look, with actions off.
      expect(find.textContaining('View only. You are not assigned'), findsOneWidget);
      final call = find.widgetWithText(FilledButton, 'Patient is here: start service');
      expect(call, findsNothing); // ST1 is serving A-014 (in service), so the complete button is shown instead
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Complete this step')).onPressed, isNull);
    });

    testWidgets('fits a phone without overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST3'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
