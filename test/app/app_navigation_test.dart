import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_session.dart';

/// Builds the real app with a fake session and opens [location].
Future<void> open(WidgetTester tester, FakeSession session, String location) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(IntakeQueueApp(session: session));
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('landing page shows the two ways in', (tester) async {
    await open(tester, FakeSession(), Routes.landing);
    expect(find.text('For patients'), findsOneWidget);
    expect(find.text('For RHU staff'), findsOneWidget);
    // The footer has the same links further down; the first ones are in the hero.
    expect(find.text('Patient log in'), findsWidgets);
    await tester.tap(find.text('Admin and staff log in').first);
    await tester.pumpAndSettle();
    expect(find.text('Admin / Staff log in'), findsOneWidget);
  });

  testWidgets('a guest opening a patient page gets the log in, then lands on the page after logging in', (
    tester,
  ) async {
    final session = FakeSession();
    await open(tester, session, Routes.patientBook);
    expect(find.text('Log in'), findsWidgets);

    await tester.enterText(find.byKey(const Key('login-email')), 'patient@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret-pass');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    expect(session.lastEmail, 'patient@example.com');
    expect(find.text('Book an appointment'), findsWidgets);
  });

  testWidgets('staff with a temporary password must set their own before anything else', (tester) async {
    await open(tester, FakeSession(staffSession(StaffRole.healthWorker, mustChangePassword: true)), Routes.staff);
    expect(find.text('Set your password'), findsOneWidget);
    expect(find.text('Station queues'), findsNothing);
  });

  testWidgets('the station queue opens at the station in the address, with every station listed', (tester) async {
    await open(tester, FakeSession(staffSession(StaffRole.desk)), Routes.station('ST3'));
    // Menu label and page title are the same words.
    expect(find.text('Station queues'), findsNWidgets(2));
    // Consultation's own number is on its tab and on the big panel.
    expect(find.text('A-009'), findsNWidgets(2));
    expect(find.text('Pharmacy'), findsWidgets);
  });

  testWidgets('a patient opens My queue from the bottom menu and sees the live queue page', (tester) async {
    await open(tester, FakeSession(const SessionSnapshot.patient()), Routes.patient);
    await tester.tap(find.text('My queue').last);
    await tester.pumpAndSettle();
    expect(find.text('Go to Vital Signs'), findsOneWidget);
    expect(find.textContaining('Sample numbers'), findsOneWidget);
  });

  testWidgets('a health worker does not see the desk or admin menus', (tester) async {
    await open(tester, FakeSession(staffSession(StaffRole.healthWorker)), Routes.staff);
    expect(find.text('Station queues'), findsWidgets);
    expect(find.text('Front desk'), findsNothing);
    // Only the work areas the role can open, and only the pages of the open area.
    expect(find.text('Records'), findsNothing);
    expect(find.text('Admin'), findsNothing);
    expect(find.text('Possible trends'), findsNothing);
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Possible trends'), findsOneWidget);
    expect(find.text('Front desk'), findsNothing);
  });

  testWidgets('landing shows the live queue numbers, never a name', (tester) async {
    await open(tester, FakeSession(), Routes.landing);
    expect(find.text('Now serving'), findsOneWidget);
    expect(find.text('B-030'), findsOneWidget);
    expect(find.textContaining('Sample numbers'), findsOneWidget);
    expect(find.textContaining('Patient 1'), findsNothing);
  });

  testWidgets('every staff page is in a work area, and no area is longer than a screen', (tester) async {
    await open(tester, FakeSession(staffSession(StaffRole.admin)), Routes.desk);
    for (final (area, page) in const [
      ('Reports', 'Barangay map'),
      ('Records', 'Data privacy requests'),
      ('Admin', 'Simulated datasets'),
      ('Queue', 'Close the day'),
    ]) {
      await tester.tap(find.text(area).first);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text(page).first).dy, lessThan(900), reason: area);
    }
  });

  testWidgets('on a phone the staff menu shows the same areas, and log out', (tester) async {
    await open(tester, FakeSession(staffSession(StaffRole.admin)), Routes.desk);
    tester.view.physicalSize = const Size(360, 740);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Records'));
    await tester.pumpAndSettle();
    expect(find.text('Front desk').hitTestable(), findsNothing);
    await tester.tap(find.text('Patient records'));
    await tester.pumpAndSettle();
    expect(find.text('Patient records'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone the patient logs out from the menu of the bar', (tester) async {
    final session = FakeSession(const SessionSnapshot.patient());
    await open(tester, session, Routes.patientProfile);
    tester.view.physicalSize = const Size(420, 900);
    await tester.pumpAndSettle();
    // The Account page does not repeat Log out; the menu has it.
    expect(find.text('Log out'), findsNothing);
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(session.snapshot.kind, isNot(UserKind.guest));
    await tester.tap(find.byKey(const Key('confirm-log-out')));
    await tester.pumpAndSettle();
    expect(session.snapshot.kind, UserKind.guest);
  });

  testWidgets('front desk staff are stopped at admin pages', (tester) async {
    await open(tester, FakeSession(staffSession(StaffRole.desk)), Routes.adminSettings);
    expect(find.text('Not available for your account'), findsOneWidget);
  });

  testWidgets('logging out returns to the public pages', (tester) async {
    final session = FakeSession(staffSession(StaffRole.admin));
    await open(tester, session, Routes.admin);
    expect(find.text('Admin'), findsWidgets);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stay logged in'));
    await tester.pumpAndSettle();
    expect(session.snapshot.staff, isNotNull);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-log-out')));
    await tester.pumpAndSettle();
    expect(find.text('Admin / Staff log in'), findsOneWidget);
  });

  testWidgets('the public display opens without logging in', (tester) async {
    await open(tester, FakeSession(), Routes.display);
    expect(find.text('RHU Luisiana queue'), findsOneWidget);
    expect(find.text('Sample numbers', findRichText: true), findsNothing);
    expect(find.textContaining('Sample numbers'), findsOneWidget);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.displayFor('ST1'));
    await tester.pumpAndSettle();
    expect(find.text('Now calling'), findsOneWidget);
  });

  testWidgets('one station on a TV has a way back to all stations; on a phone the site bar is the way back', (tester) async {
    await open(tester, FakeSession(), Routes.displayFor('ST1'));
    expect(find.byType(AppBar), findsNothing, reason: 'no menu bar on a TV');
    expect(find.text('Display settings'), findsOneWidget);
    await tester.tap(find.text('Show all stations'));
    await tester.pumpAndSettle();
    expect(find.text('RHU Luisiana queue'), findsOneWidget);

    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.displayFor('ST1'));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('Show all stations'), findsNothing, reason: 'the bar has Queue Display');
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Queue Display'));
    await tester.pumpAndSettle();
    expect(find.text('RHU Luisiana queue'), findsOneWidget);
  });

  testWidgets('on a TV the board fills the screen; on a phone the site bar stays', (tester) async {
    await open(tester, FakeSession(), Routes.display);
    expect(find.text('Help'), findsNothing, reason: 'no menu bar on a TV');
    expect(find.text('Display settings'), findsOneWidget, reason: 'the display settings move to the footer');
    expect(find.text('Exit display'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    // The bar's Home leaves the page, and the screen setup is for the TV, so the phone has neither. Nor does the
    // bar link to the page it is on.
    expect(find.text('Exit display'), findsNothing);
    expect(find.text('One station'), findsNothing);
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Queue Display'), findsNothing);
  });

  testWidgets('the prediction screen carries the simulated-data label', (tester) async {
    await open(tester, FakeSession(staffSession(StaffRole.healthWorker)), Routes.reportsPrediction);
    expect(find.text('Simulated data · possible trend for staff review · not a diagnosis'), findsOneWidget);
  });
}
