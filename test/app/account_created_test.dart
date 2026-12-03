import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/role_guard.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/features/patient/auth/patient_setup_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_session.dart';

const _newPatient = SessionSnapshot.patient(needsDetails: true);
final _pendingStaff = SessionSnapshot.inactiveStaff(
  staffProfile(StaffRole.desk, approvalStatus: 'pending', active: false),
);

String? _guard(String path, SessionSnapshot s, {bool created = true}) =>
    guardRedirect(Uri.parse(path), s, accountCreated: created);

void main() {
  group('the guard after the confirmation link', () {
    test('a new account goes on with the sign-up instead of the landing page', () {
      expect(_guard(Routes.landing, _newPatient), Routes.patient);
      expect(_guard(Routes.patient, _newPatient), Routes.patientSetup);
      expect(_guard(Routes.landing, _pendingStaff), Routes.accountDisabled);
    });
    test('everyone else may stay on the landing page', () {
      expect(_guard(Routes.landing, _newPatient, created: false), isNull);
      expect(_guard(Routes.landing, const SessionSnapshot.guest(), created: false), isNull);
    });
    test('a password reset still comes first', () {
      expect(_guard(Routes.landing, const SessionSnapshot.recovering()), Routes.resetPassword);
    });
  });

  testWidgets('opening the link shows the popup once, on the basic information page', (tester) async {
    final session = FakeSession(_newPatient)..accountCreated = true;
    await tester.pumpWidget(IntakeQueueApp(session: session));
    await tester.pumpAndSettle();

    expect(find.byType(PatientSetupScreen), findsOneWidget);
    expect(find.text('Account created successfully'), findsOneWidget);

    await tester.tap(find.byKey(const Key('account-created-ok')));
    await tester.pumpAndSettle();
    expect(find.text('Account created successfully'), findsNothing);
    expect(find.byType(PatientSetupScreen), findsOneWidget);
    expect(session.accountCreated, isFalse);
  });

  testWidgets('new staff are told to wait for approval', (tester) async {
    await tester.pumpWidget(IntakeQueueApp(session: FakeSession(_pendingStaff)..accountCreated = true));
    await tester.pumpAndSettle();
    expect(find.text('Account not active'), findsOneWidget);
    expect(find.textContaining('must approve it'), findsOneWidget);
  });

  testWidgets('a tab still on another page moves on and shows the popup', (tester) async {
    final session = FakeSession();
    await tester.pumpWidget(IntakeQueueApp(session: session));
    await tester.pumpAndSettle();
    session.accountCreated = true;
    session.snapshot = _newPatient;
    await tester.pumpAndSettle();
    expect(find.byType(PatientSetupScreen), findsOneWidget);
    expect(find.text('Account created successfully'), findsOneWidget);
  });

  testWidgets('a normal log in shows no popup', (tester) async {
    await tester.pumpWidget(IntakeQueueApp(session: FakeSession(_newPatient)));
    await tester.pumpAndSettle();
    expect(find.text('Account created successfully'), findsNothing);
  });
}
