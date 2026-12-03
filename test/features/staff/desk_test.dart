import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/desk.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/features/staff/desk/desk_screen.dart';
import 'package:intakequeue_app/features/staff/widgets/door_panel.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Refuses every booking, like a slot that another desk just filled.
class _FullSlots extends SampleDeskSource {
  @override
  Future<DeskBooking> book({
    required int patientId,
    required String serviceId,
    required String purposeCode,
    required int slotId,
    required DateTime date,
  }) async => throw const QueueActionException('That time slot was just filled. Please choose another one.');
}

/// The desk screen inside a router, so its buttons can open Check in and Walk-in.
Future<GoRouter> _pump(WidgetTester tester, SampleDeskSource source) async {
  tester.view.physicalSize = const Size(1400, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: Routes.desk,
    routes: [
      GoRoute(
        path: Routes.desk,
        builder: (_, _) => Scaffold(body: DeskScreen(source: source)),
      ),
      GoRoute(path: Routes.deskCheckIn, builder: (_, s) => Text('check in ${s.uri.queryParameters['ref'] ?? ''}')),
      GoRoute(path: Routes.deskWalkIn, builder: (_, _) => const Text('walk-in page')),
    ],
  );
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(staffSession(StaffRole.desk)),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  group('sample desk data', () {
    test('today has bookings in several slots and the counters agree', () async {
      final source = SampleDeskSource();
      final bookings = await source.todaysBookings();
      expect(bookings.map((b) => b.startsAt).toSet().length, greaterThan(1));
      final counts = await source.todaysCounts();
      expect(counts.checkedIn, bookings.where((b) => b.status == 'checked_in').length);
    });

    test('a booking that needs a new date shows Please reschedule', () {
      const b = DeskBooking(
        appointmentId: 1,
        referenceNo: 'IQ-000001',
        patientId: 1,
        patientName: 'Sample Patient 1',
        serviceId: 'S01',
        serviceName: 'General Medicine',
        startsAt: '08:00',
        status: 'booked',
        needsReschedule: true,
      );
      expect(b.shownStatus, 'Please reschedule');
    });
  });

  group('front desk screen', () {
    testWidgets("lists today's bookings under their slot times", (tester) async {
      await _pump(tester, SampleDeskSource());
      expect(find.text('8:00 AM'), findsOneWidget);
      expect(find.text('9:00 AM'), findsOneWidget);
      expect(find.text('Sample Patient 1'), findsOneWidget);
      expect(find.text('IQ-000101'), findsOneWidget);
    });

    testWidgets('search by reference, name or patient no.', (tester) async {
      await _pump(tester, SampleDeskSource());
      await tester.enterText(find.widgetWithText(TextField, 'Search today'), 'iq-000102');
      await tester.pumpAndSettle();
      expect(find.text('Sample Patient 2'), findsOneWidget);
      expect(find.text('Sample Patient 1'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Search today'), 'patient 5');
      await tester.pumpAndSettle();
      expect(find.text('Sample Patient 5'), findsOneWidget);
      expect(find.text('Sample Patient 2'), findsNothing);
    });

    testWidgets('counters show checked in, waiting and done', (tester) async {
      final source = SampleDeskSource();
      final counts = await source.todaysCounts();
      await _pump(tester, source);
      // Also the status of a checked-in row.
      expect(find.text('Checked in'), findsWidgets);
      expect(find.text('Waiting'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('${counts.checkedIn}'), findsWidgets);
    });

    testWidgets('Check in opens Check in with the reference number', (tester) async {
      await _pump(tester, SampleDeskSource());
      final row = find.ancestor(of: find.text('IQ-000101'), matching: find.byType(Card));
      await tester.tap(find.descendant(of: row, matching: find.text('Check in')));
      await tester.pumpAndSettle();
      expect(find.text('check in IQ-000101'), findsOneWidget);
    });

    testWidgets('Please reschedule rows offer Book again, not Check in', (tester) async {
      await _pump(tester, SampleDeskSource());
      final row = find.ancestor(of: find.text('IQ-000104'), matching: find.byType(Card));
      expect(find.descendant(of: row, matching: find.text('Please reschedule')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Book again')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Check in')), findsNothing);
    });

    testWidgets('book for a patient: find, purpose, date, slot; the new booking is listed', (tester) async {
      final source = SampleDeskSource();
      await _pump(tester, source);
      await tester.tap(find.text('Book for a patient'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'patient 6');
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Patient 6, Sample'));
      await tester.pumpAndSettle();
      await _bookFirstSlot(tester);
      expect(find.descendant(of: find.byType(DoorPanel), matching: find.text('IQ-000200')), findsOneWidget);
      final today = await source.todaysBookings();
      expect(today.where((b) => b.patientName == 'Sample Patient 6' && b.status == 'booked'), isNotEmpty);
    });

    testWidgets('a refusal is shown and the list reloads', (tester) async {
      await _pump(tester, _FullSlots());
      await tester.tap(find.text('Book for a patient'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'patient 6');
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Patient 6, Sample'));
      await tester.pumpAndSettle();
      await _bookFirstSlot(tester);
      expect(find.text('That time slot was just filled. Please choose another one.'), findsOneWidget);
    });
  });
}

/// Purpose, today's date, the first open slot, then Book.
Future<void> _bookFirstSlot(WidgetTester tester) async {
  final purpose = find.byType(DropdownMenuFormField<String>).first;
  await tester.ensureVisible(purpose);
  await tester.tap(purpose);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Check-up or illness').last);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Today'));
  await tester.tap(find.text('Today'));
  await tester.pumpAndSettle();
  final slot = find.byWidgetPredicate((w) => w is ChoiceChip && (w.label as Text).data!.contains('left'));
  await tester.ensureVisible(slot.first);
  await tester.tap(slot.first);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Book'));
  await tester.tap(find.text('Book'));
  await tester.pumpAndSettle();
}
