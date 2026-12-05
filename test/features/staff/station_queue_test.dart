import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/sample_station_queue_source.dart';
import 'package:intakequeue_app/data/repositories/station_queue_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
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

    test('reopen undoes a completed step: back at the station, in its old place', () async {
      final source = SampleStationQueueSource();
      final served = (await source.queue('ST1')).current!;
      await source.completeStep(served.entryId);
      expect((await source.queue('ST2')).waiting.map((e) => e.queueLabel), contains(served.queueLabel));
      await source.reopen(served.entryId, reason: 'Completed by mistake');
      expect((await source.queue('ST2')).entries.map((e) => e.queueLabel), isNot(contains(served.queueLabel)));
      // A-014 joined first, so it is first of the regular lane again (the priority lane still goes first).
      final st1 = (await source.queue('ST1')).waiting.where((e) => !e.isPriority);
      expect(st1.first.queueLabel, served.queueLabel);
    });

    test('reopen is refused once the next station has called the patient', () async {
      final source = SampleStationQueueSource();
      final served = (await source.queue('ST4')).current!;
      await source.completeStep(served.entryId);
      // Last station of the route: the visit ended, but the step can still be reopened.
      await source.reopen(served.entryId, reason: 'Completed by mistake');
      expect((await source.queue('ST4')).waiting.map((e) => e.queueLabel), contains(served.queueLabel));

      final first = (await source.queue('ST3')).current!;
      await source.completeStep(first.entryId);
      // Call at Pharmacy until this number is called there.
      while (!(await source.queue('ST4')).active.any((e) => e.entryId == first.entryId)) {
        expect(await source.callNext('ST4'), isTrue);
      }
      expect(() => source.reopen(first.entryId, reason: 'Too late'), throwsA(isA<QueueActionException>()));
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
      await tester.tap(find.textContaining('All services'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('F · Dental (1)').last);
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

    testWidgets('a completed step can be undone from the message that confirms it', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST1'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Complete this step'));
      await tester.pumpAndSettle();
      expect(find.text('A-014: step completed here. It moves on to its next station.'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Undo'));
      await tester.pumpAndSettle();
      // Not called back by itself: the note says where it is and who Call next takes first.
      expect(
        find.text('A-014 is back in line here at place 2. Call next calls A-015 first (priority lane).'),
        findsOneWidget,
      );
      expect(find.text('No one yet'), findsOneWidget);
    });

    testWidgets('Undo ends with the next action, so it never acts on a later moment', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST1'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Complete this step'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, 'Undo'), findsOneWidget);
      await tester.tap(_button('Call next'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextButton, 'Undo'), findsNothing);
      expect(find.textContaining('step completed'), findsNothing);
    });

    testWidgets('Undo expires after two minutes; the words stay', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST1'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Complete this step'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 2));
      expect(find.widgetWithText(TextButton, 'Undo'), findsNothing);
      expect(find.textContaining('step completed'), findsOneWidget);
    });

    testWidgets('only the panel the keys act on shows them', (tester) async {
      _wide(tester);
      final source = SampleStationQueueSource();
      // Two numbers called at once (the race two staff can cause), besides A-014 in service.
      await source.callNext('ST1');
      await source.callNext('ST1');
      final q = await source.queue('ST1');
      expect(q.active.where((e) => e.status == 'called').length, 2);
      await tester.pumpWidget(_app(source, station: 'ST1'));
      await tester.pumpAndSettle();
      expect(find.text('S'), findsOneWidget);
      expect(find.text('R'), findsOneWidget);
    });

    testWidgets('a screen reader can press Transfer', (tester) async {
      _wide(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST2'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Wrong station: transfer B-007')),
        matchesSemantics(
          label: 'Wrong station: transfer B-007',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isEnabled: true,
          hasEnabledState: true,
          isFocusable: true,
        ),
      );
      semantics.dispose();
    });

    testWidgets('keys on a desk PC: N calls next, S starts, C completes', (tester) async {
      _wide(tester);
      final source = SampleStationQueueSource();
      await source.completeStep((await source.queue('ST1')).current!.entryId);
      await tester.pumpWidget(_app(source, station: 'ST1'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.pumpAndSettle();
      expect(find.text('Now calling'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(find.text('In service'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pumpAndSettle();
      expect(find.text('No one yet'), findsOneWidget);
    });

    testWidgets('a health worker sees which station is theirs', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(_Assigned({'ST3'}), role: StaffRole.healthWorker));
      await tester.pumpAndSettle();
      expect(find.text('Yours'), findsOneWidget);
      // With no station in the address, their own station opens: its number is on the big panel.
      expect(find.text('In service'), findsOneWidget);
      expect(find.text('A-009'), findsNWidgets(2));
    });

    testWidgets('two numbers active at once are both named at the top', (tester) async {
      _wide(tester);
      final source = SampleStationQueueSource();
      await source.callNext('ST1');
      await tester.pumpWidget(_app(source, station: 'ST1'));
      await tester.pumpAndSettle();
      expect(find.text('2 active:'), findsOneWidget);
      expect(find.byType(ActionChip), findsNWidgets(2));
      // The tab says there is one more than the number it names.
      expect(find.text('A-014 +1'), findsOneWidget);
    });

    testWidgets('a transfer can be undone from the line that confirms it', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST2'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Transfer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('To station'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3. Consultation').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wrong service chosen'));
      await tester.tap(find.widgetWithText(FilledButton, 'Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('B-007 transferred to Consultation, same number'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Undo'));
      await tester.pumpAndSettle();
      expect(
        find.text('B-007 is back in line here at place 2. Call next calls K-005 first (priority lane).'),
        findsOneWidget,
      );
    });

    testWidgets('no key hint on a button that is off', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(_Assigned({'ST3'}), station: 'ST1', role: StaffRole.healthWorker));
      await tester.pumpAndSettle();
      expect(find.text('C'), findsNothing);
      expect(find.text('N'), findsNothing);
    });

    testWidgets('a key does nothing while its button is off', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(_Assigned({'ST3'}), station: 'ST2', role: StaffRole.healthWorker));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(find.text('Now calling'), findsOneWidget);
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
      await tester.tap(find.widgetWithText(FilledButton, 'Skip B-007'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Skipped (1)'), findsOneWidget);
      await tester.tap(find.text('Put back in queue'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Patient was in the restroom');
      await tester.tap(find.widgetWithText(FilledButton, 'Put back'));
      await tester.pumpAndSettle();
      // An empty Skipped list is not shown.
      expect(find.textContaining('Skipped ('), findsNothing);
    });

    testWidgets('a health worker is view only at a station they are not assigned to', (tester) async {
      tester.view.physicalSize = const Size(1400, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(_Assigned({'ST3'}), station: 'ST1', role: StaffRole.healthWorker));
      await tester.pumpAndSettle();
      // Asked for ST1 but may only work ST3: still opens ST1 to look, with actions off.
      expect(find.textContaining('View only. You are not assigned'), findsOneWidget);
      // No action buttons drawn at all, only the record to read.
      expect(_button('Complete this step'), findsNothing);
      expect(_button('Transfer'), findsNothing);
      expect(_button('View service record'), findsOneWidget);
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

  group('pause and resume', () {
    testWidgets('pausing needs a reason, shows why, and resuming opens the station again', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST1'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Pause station'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Pause station'));
      await tester.pumpAndSettle();
      expect(find.text('A reason is required'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '  Staff on break ');
      await tester.tap(find.widgetWithText(FilledButton, 'Pause station'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Staff on break. Calling is off; waiting patients keep their place.'), findsOneWidget);
      expect(_button('Pause station'), findsNothing);
      await tester.tap(_button('Resume station'));
      await tester.pumpAndSettle();
      // The dialog's button; the band's one is behind it.
      await tester.tap(find.widgetWithText(FilledButton, 'Resume station').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Staff on break'), findsNothing);
      expect(_button('Pause station'), findsOneWidget);
    });

    testWidgets('the front desk may move the waiting patients to another station', (tester) async {
      _wide(tester);
      final source = SampleStationQueueSource();
      await tester.pumpWidget(_app(source, station: 'ST1'));
      await tester.pumpAndSettle();
      final waiting = (await source.queue('ST1')).waiting.length;
      await tester.tap(_button('Pause station'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'No nurse this hour');
      await tester.tap(find.text('Keep them here'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move them to 3. Consultation').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Pause station'));
      await tester.pumpAndSettle();
      expect(find.textContaining('$waiting waiting patients moved to Consultation'), findsOneWidget);
      expect((await source.queue('ST1')).waiting, isEmpty);
    });

    testWidgets('a health worker may pause their station but not move patients', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(_Assigned({'ST1'}), station: 'ST1', role: StaffRole.healthWorker));
      await tester.pumpAndSettle();
      await tester.tap(_button('Pause station'));
      await tester.pumpAndSettle();
      expect(find.text('Keep them here'), findsNothing);
    });

    testWidgets('no pause button at a station the person is not assigned to', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(_Assigned({'ST3'}), station: 'ST1', role: StaffRole.healthWorker));
      await tester.pumpAndSettle();
      expect(_button('Pause station'), findsNothing);
    });
  });

  group('call next follows the number of servers', () {
    testWidgets('while a patient is served, call next is off and says why', (tester) async {
      _wide(tester);
      await tester.pumpWidget(_app(SampleStationQueueSource(), station: 'ST1'));
      await tester.pumpAndSettle();
      // No grey button taking space: the sentence alone says why calling waits.
      expect(_button('Call next'), findsNothing);
      expect(find.text('Finish or skip A-014 before calling the next number.'), findsOneWidget);
    });

    testWidgets('two numbers called at once (two staff, same moment) are both shown', (tester) async {
      _wide(tester);
      final source = SampleStationQueueSource();
      // The database allows this race; the screen must not hide the second number.
      await source.callNext('ST1');
      await tester.pumpWidget(_app(source, station: 'ST1'));
      await tester.pumpAndSettle();
      expect(find.text('In service'), findsOneWidget);
      expect(find.text('Now calling'), findsOneWidget);
      expect(find.text('Finish or skip a current number before calling the next one.'), findsOneWidget);
    });
  });

  group('plain error messages', () {
    test('the database\'s own sentences are kept', () {
      final e = SupabaseStationQueueSource.describe(
        const PostgrestException(message: 'This station is paused', code: '23514'),
      );
      expect(e.message, 'This station is paused');
    });

    test('row level security becomes a sentence about permission', () {
      final e = SupabaseStationQueueSource.describe(
        const PostgrestException(message: 'new row violates row-level security policy for table "x"', code: '42501'),
      );
      expect(e.message, QueueActionException.notAllowed);
      expect(e.message, isNot(contains('row-level')));
    });

    test('a status race, a duplicate and anything unknown get plain words', () {
      String m(String message, String code) =>
          SupabaseStationQueueSource.describe(PostgrestException(message: message, code: code)).message;
      expect(m('Invalid queue status change: skipped to in_service', '23514'), QueueActionException.changed);
      expect(m('duplicate key value violates unique constraint "x"', '23505'), QueueActionException.duplicate);
      expect(m('column "x" does not exist', '42703'), QueueActionException.unknown);
    });

    test('a lost connection says so', () {
      expect(
        QueueActionException.unexpected(Exception('ClientException: Failed to fetch')).message,
        QueueActionException.offline,
      );
      expect(QueueActionException.unexpected(StateError('boom')).message, QueueActionException.unknown);
    });

    testWidgets('an unexpected error during an action is shown in plain words', (tester) async {
      _wide(tester);
      final source = _Broken();
      await source.completeStep((await source.queue('ST1')).current!.entryId);
      await tester.pumpWidget(_app(source, station: 'ST1'));
      await tester.pumpAndSettle();
      await tester.tap(_button('Call next'));
      await tester.pumpAndSettle();
      // Names the action that failed, and offers Try again.
      expect(find.text('Could not call the next number. Something went wrong.'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);
      expect(find.textContaining('boom'), findsNothing);
    });
  });
}

/// Fails with a programming error, not a database refusal.
class _Broken extends SampleStationQueueSource {
  @override
  Future<bool> callNext(String stationId) async => throw StateError('boom');
}

void _wide(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A button by its label, with or without an icon.
Finder _button(String label) => find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());
