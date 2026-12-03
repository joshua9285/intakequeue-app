import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/desk.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/desk_source.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/features/staff/desk/check_in_screen.dart';
import 'package:intakequeue_app/features/staff/widgets/door_panel.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Refuses like a patient who came after the no-show cutoff.
class _TooLate extends SampleDeskSource {
  @override
  Future<IssuedNumber> checkIn(int appointmentId, {String? priority}) async =>
      throw const QueueActionException('Past the no-show cutoff; mark as no-show and serve as walk-in');
}

Future<void> _pump(WidgetTester tester, SampleDeskSource source, {String? ref}) async {
  tester.view.physicalSize = const Size(1400, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: ref == null ? Routes.deskCheckIn : '${Routes.deskCheckIn}?ref=$ref',
    routes: [
      GoRoute(
        path: Routes.deskCheckIn,
        builder: (_, s) => Scaffold(
          body: CheckInScreen(source: source, reference: s.uri.queryParameters['ref']),
        ),
      ),
      GoRoute(path: Routes.deskWalkIn, builder: (_, s) => Text('walk-in ${s.uri.queryParameters['patient']}')),
    ],
  );
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(staffSession(StaffRole.desk)),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(FilledButton, label);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  test('reference number is normalised', () {
    expect(DeskSource.normaliseReference(' iq-000123 '), 'IQ-000123');
    expect(DeskSource.normaliseReference('IQ000123'), 'IQ-000123');
    expect(DeskSource.normaliseReference('123'), 'IQ-000123');
  });

  testWidgets('a typed reference finds the booking', (tester) async {
    await _pump(tester, SampleDeskSource());
    await tester.enterText(find.widgetWithText(TextField, 'Reference number'), '101');
    await _tap(tester, find.text('Find'));
    expect(find.text('Sample Patient 1'), findsOneWidget);
    expect(find.text('IQ-000101'), findsOneWidget);
  });

  testWidgets('an unknown reference says so', (tester) async {
    await _pump(tester, SampleDeskSource(), ref: 'IQ-999999');
    expect(find.textContaining('No booking with IQ-999999'), findsOneWidget);
  });

  testWidgets('check in needs the identity tick', (tester) async {
    await _pump(tester, SampleDeskSource(), ref: 'IQ-000101');
    expect(tester.widget<FilledButton>(_button('Check in')).onPressed, isNull);
    await _tap(tester, find.text('Identity checked (name and birthdate)'));
    expect(tester.widget<FilledButton>(_button('Check in')).onPressed, isNotNull);
  });

  testWidgets('check in saves card numbers, then shows the number large', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source, ref: 'IQ-000102');
    expect(find.text('Ask to see the card, then type its number.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'PhilHealth number'), '12-345678901-2');
    await _tap(tester, find.text('Identity checked (name and birthdate)'));
    await _tap(tester, _button('Check in'));
    final door = find.byType(DoorPanel);
    expect(find.descendant(of: door, matching: find.text('E-001')), findsOneWidget);
    expect(find.descendant(of: door, matching: find.text('Go to Vital Signs')), findsOneWidget);
    expect(source.patientById(2).philhealthNo, '12-345678901-2');
  });

  testWidgets('a senior is suggested the priority lane and keeps it', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source, ref: 'IQ-000101');
    expect(find.text('Suggested'), findsOneWidget);
    await _tap(tester, find.text('Identity checked (name and birthdate)'));
    await _tap(tester, _button('Check in'));
    expect(find.descendant(of: find.byType(DoorPanel), matching: find.text('Priority lane')), findsOneWidget);
  });

  testWidgets('already checked in shows the existing number', (tester) async {
    await _pump(tester, SampleDeskSource(), ref: 'IQ-000103');
    expect(find.descendant(of: find.byType(DoorPanel), matching: find.text('F-001')), findsOneWidget);
    expect(find.text('Already checked in today'), findsOneWidget);
    expect(_button('Check in'), findsNothing);
  });

  testWidgets('a booking for another day offers walk-in', (tester) async {
    final source = SampleDeskSource();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final b = await source.book(patientId: 6, serviceId: 'S01', purposeCode: 'checkup', slotId: 1, date: tomorrow);
    await _pump(tester, source, ref: b.referenceNo);
    expect(find.textContaining('not today'), findsOneWidget);
    await _tap(tester, find.text('Serve as walk-in'));
    expect(find.text('walk-in 6'), findsOneWidget);
  });

  testWidgets('Please reschedule bookings are not checked in', (tester) async {
    await _pump(tester, SampleDeskSource(), ref: 'IQ-000104');
    expect(find.textContaining('Delayed past closing time'), findsOneWidget);
    expect(_button('Check in'), findsNothing);
    expect(find.text('Serve as walk-in'), findsOneWidget);
  });

  testWidgets('too late offers Serve as walk-in', (tester) async {
    await _pump(tester, _TooLate(), ref: 'IQ-000101');
    await _tap(tester, find.text('Identity checked (name and birthdate)'));
    await _tap(tester, _button('Check in'));
    expect(find.text('Past the no-show cutoff; mark as no-show and serve as walk-in'), findsOneWidget);
    await _tap(tester, find.text('Serve as walk-in'));
    expect(find.text('walk-in 1'), findsOneWidget);
  });

  testWidgets('someone else checked in first: the booking reloads', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source, ref: 'IQ-000101');
    await tester.runAsync(() => source.checkIn(101)); // another desk
    await _tap(tester, find.text('Identity checked (name and birthdate)'));
    await _tap(tester, _button('Check in'));
    expect(find.text('Already checked in today'), findsOneWidget);
    expect(find.descendant(of: find.byType(DoorPanel), matching: find.text('A-001')), findsOneWidget);
  });

  testWidgets('tapping twice issues one number', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source, ref: 'IQ-000101');
    await _tap(tester, find.text('Identity checked (name and birthdate)'));
    await tester.ensureVisible(_button('Check in'));
    await tester.tap(_button('Check in'));
    await tester.pump();
    await tester.tap(_button('Check in'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(source.checkInCalls, 1);
  });

  testWidgets('Next patient clears the page', (tester) async {
    await _pump(tester, SampleDeskSource(), ref: 'IQ-000101');
    await _tap(tester, find.text('Identity checked (name and birthdate)'));
    await _tap(tester, _button('Check in'));
    await _tap(tester, find.text('Next patient'));
    expect(find.byType(DoorPanel), findsNothing);
    expect(find.text('Sample Patient 1'), findsNothing);
  });
}
