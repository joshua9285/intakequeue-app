import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/role_guard.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/core/utils/validators.dart';
import 'package:intakequeue_app/core/widgets/login_form.dart';
import 'package:intakequeue_app/data/models/new_account.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/patient_repository.dart';
import 'package:intakequeue_app/data/repositories/staff_repository.dart';
import 'package:intakequeue_app/features/admin/staff_accounts/staff_accounts_screen.dart';
import 'package:intakequeue_app/features/patient/auth/patient_setup_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../helpers/fake_session.dart';
import '../helpers/person_fields.dart';

class FakePatients implements PatientRepository {
  /// Set to true to make the check say "possible existing record".
  bool existing = false;
  bool failCheck = false;
  int checks = 0;
  Map<String, dynamic>? saved;
  String? consentBy;
  bool? guardian;

  @override
  Future<List<Barangay>> barangays() async => [
    (code: '0403412001', name: 'Dela Paz', isOutside: false),
    (code: '0000000000', name: 'Outside Luisiana', isOutside: true),
  ];

  @override
  Future<bool> possibleExistingRecord({
    required String firstName,
    required String lastName,
    required String birthdate,
  }) async {
    checks++;
    if (failCheck) throw Exception('offline');
    return existing;
  }

  @override
  Future<void> saveOwnRecord(
    Map<String, dynamic> details, {
    required String consentBy,
    required bool isGuardian,
  }) async {
    saved = details;
    this.consentBy = consentBy;
    guardian = isGuardian;
  }
}

class FakeStaff implements StaffRepository {
  StaffRole? approvedAs;

  @override
  Future<List<StaffAccount>> accounts() async => [
    (
      id: '1',
      name: 'Sample Nurse',
      position: 'Nurse',
      username: 'sample.nurse',
      role: approvedAs,
      status: approvedAs == null ? 'pending' : 'approved',
      active: true,
    ),
  ];

  @override
  Future<void> approve(String userId, StaffRole role, {required bool canEnterDiagnosis}) async => approvedAs = role;

  @override
  Future<void> reject(String userId, String reason) async {}
}

void size(WidgetTester t, [Size s = const Size(1280, 2600)]) {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> open(WidgetTester t, FakeSession session, String location) async {
  await t.pumpWidget(IntakeQueueApp(key: UniqueKey(), session: session));
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(location);
  await t.pumpAndSettle();
}

Future<void> type(WidgetTester t, String label, String text) async {
  await t.enterText(find.widgetWithText(TextFormField, label), text);
  await t.pumpAndSettle();
}

Future<void> press(WidgetTester t, String label) async {
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

Future<FakePatients> openSetup(WidgetTester t) async {
  size(t);
  final patients = FakePatients();
  await t.pumpWidget(
    SessionScope(
      session: FakeSession(const SessionSnapshot.patient(needsDetails: true)),
      child: MaterialApp(home: PatientSetupScreen(repository: patients)),
    ),
  );
  await t.pumpAndSettle();
  return patients;
}

Future<void> fillSetup(WidgetTester t, String birthdate, String barangay) async {
  await type(t, 'Last name', 'Reyes');
  await type(t, 'First name', 'Sample');
  await enterBirthdate(t, birthdate);
  await type(t, 'Contact number', '0917 000 0001');
  await chooseSex(t, 'Female');
  await press(t, 'Barangay');
  await press(t, barangay);
}

void main() {
  testWidgets('both modes and their forms fit a phone', (t) async {
    size(t, const Size(360, 740));
    for (final route in [Routes.landing, Routes.login, Routes.register, Routes.staffLogin, Routes.staffRegister]) {
      await open(t, FakeSession(), route);
      expect(t.takeException(), isNull, reason: route);
    }
  });

  testWidgets('login and sign-up pages fit every width, and lead to the other site', (t) async {
    for (final width in [320.0, 700.0, 959.0, 960.0, 1366.0, 2560.0]) {
      size(t, Size(width, 620));
      for (final route in [Routes.login, Routes.register, Routes.staffLogin, Routes.staffRegister]) {
        await open(t, FakeSession(), route);
        expect(t.takeException(), isNull, reason: '$route at $width');
      }
    }
    await open(t, FakeSession(), Routes.login);
    await press(t, 'RHU personnel? Go to admin or staff');
    expect(find.text('Admin / Staff log in'), findsOneWidget);
    await press(t, 'Here for a visit? Go to patient');
    expect(find.text('Patient log in'), findsOneWidget);
  });

  testWidgets('patient sign-up needs the privacy notice and valid fields', (t) async {
    size(t);
    SharedPreferences.setMockInitialValues({});
    final session = FakeSession()..signUpLogsIn = false;
    await open(t, session, Routes.register);
    expect(find.text('Password'), findsNothing);
    await press(t, 'I agree');
    await press(t, 'Create account');
    expect(find.text('Give a mobile number or a username to log in with.'), findsOneWidget);
    await type(t, 'Email (optional)', 'not-an-email');
    await press(t, 'Create account');
    expect(find.text('Enter a valid email address'), findsOneWidget);
    await type(t, 'Email (optional)', ' juan@example.com ');
    await type(t, 'Mobile number', '0917 000 0001');
    await type(t, 'Password', 'secret-pass1');
    await type(t, 'Confirm password', 'other-pass1');
    await press(t, 'Create account');
    expect(find.text('Passwords do not match'), findsOneWidget);
    await type(t, 'Confirm password', 'secret-pass1');
    await press(t, 'Create account');
    expect(find.text('Check your email'), findsOneWidget);
    expect(session.lastAccount!.metadata, {'account_type': 'patient', 'mobile_number': '09170000001'});
    // The page says where the link went, and can send it again.
    expect(find.textContaining('We sent a link to juan@example.com'), findsOneWidget);
    await press(t, 'Send the link again');
    expect(session.resent, ['juan@example.com']);
  });

  testWidgets('a patient can sign up with only a mobile number, and is logged in at once', (t) async {
    size(t);
    SharedPreferences.setMockInitialValues({});
    final session = FakeSession();
    await open(t, session, Routes.register);
    await press(t, 'I agree');
    await type(t, 'Mobile number', '0917 000 0001');
    await type(t, 'Password', 'secret-pass1');
    await type(t, 'Confirm password', 'secret-pass1');
    await press(t, 'Create account');
    expect(session.lastAccount!.withoutEmail, isTrue);
    expect(session.lastAccount!.metadata, {'account_type': 'patient', 'mobile_number': '09170000001'});
    expect(find.text('Check your email'), findsNothing);
  });

  test('a placeholder address is never taken for a real email', () {
    expect(isPlaceholderEmail('0c7f@$placeholderEmailDomain'), isTrue);
    expect(isPlaceholderEmail('juan@example.com'), isFalse);
    expect(isPlaceholderEmail(null), isFalse);
    expect(const NewAccount.patient(password: 'x', mobileNumber: '09170000001').withoutEmail, isTrue);
    expect(const NewAccount.patient(email: 'juan@example.com', password: 'x').withoutEmail, isFalse);
  });

  testWidgets('declining the notice stops registration', (t) async {
    size(t);
    await open(t, FakeSession(), Routes.register);
    await press(t, 'I do not agree');
    expect(find.text('Registration stopped'), findsOneWidget);
  });

  testWidgets('staff sign-up never sends a role', (t) async {
    size(t);
    final session = FakeSession()..signUpLogsIn = false;
    await open(t, session, Routes.staffRegister);
    await type(t, 'Full name', 'Sample Nurse');
    await type(t, 'Position', 'Nurse');
    await type(t, 'Email', 'nurse@example.com');
    await type(t, 'Password', 'secret-pass1');
    await type(t, 'Confirm password', 'secret-pass1');
    await press(t, 'Create account');
    expect(find.text('Username is required'), findsOneWidget);
    await type(t, 'Username', 'sample.nurse');
    await press(t, 'Create account');
    expect(session.lastAccount!.metadata, {
      'account_type': 'staff',
      'username': 'sample.nurse',
      'full_name': 'Sample Nurse',
      'requested_position': 'Nurse',
    });
  });

  test('a patient without details goes to setup first, and never back to it after', () {
    const incomplete = SessionSnapshot.patient(needsDetails: true);
    const complete = SessionSnapshot.patient();
    expect(guardRedirect(Uri.parse(Routes.patientBook), incomplete), Routes.patientSetup);
    expect(guardRedirect(Uri.parse(Routes.patientSetup), incomplete), isNull);
    expect(guardRedirect(Uri.parse(Routes.patientSetup), complete), Routes.patient);
    expect(guardRedirect(Uri.parse(Routes.patientBook), complete), isNull);
    expect(guardRedirect(Uri.parse(Routes.patientSetup), const SessionSnapshot.guest()), startsWith(Routes.login));
  });

  testWidgets('setup saves an adult, with consent in their own name', (t) async {
    final patients = await openSetup(t);
    await fillSetup(t, '1990-02-31', 'Outside Luisiana');
    await press(t, 'Save and continue');
    expect(patients.saved, isNull, reason: 'no consent yet');
    await press(t, 'I agree to the privacy notice');
    await press(t, 'Save and continue');
    expect(
      find.text('Choose the month, then type the day and the 4-digit year, for example 5 and 1958.'),
      findsOneWidget,
    );
    await enterBirthdate(t, '1990-02-28');
    await type(t, 'Town or city', 'Cavinti');
    await press(t, 'Save and continue');
    expect(patients.saved, {
      'last_name': 'Reyes',
      'first_name': 'Sample',
      'contact_number': '09170000001',
      'outside_address': 'Cavinti',
      'birthdate': '1990-02-28',
      'sex': 'F',
      'barangay_psgc10': '0000000000',
    });
    expect((patients.consentBy, patients.guardian), ('Sample Reyes', false));
  });

  testWidgets('a name and birthdate that is already registered shows "Possible existing record" and saves nothing', (
    t,
  ) async {
    final patients = await openSetup(t);
    patients.existing = true;
    await fillSetup(t, '1990-02-28', 'Dela Paz');
    await press(t, 'I agree to the privacy notice');
    await press(t, 'Save and continue');
    expect(find.text('Possible existing record'), findsOneWidget);
    expect(find.textContaining('Correct the details instead of creating a duplicate'), findsOneWidget);
    await press(t, 'Correct details');
    expect(find.text('Possible existing record'), findsNothing);
    expect(find.text('Save and continue'), findsOneWidget, reason: 'still on the registration page');
    expect(patients.saved, isNull, reason: 'nothing was created');
  });

  testWidgets('a different person with the same name and birthdate may continue, and is asked only once', (t) async {
    final patients = await openSetup(t);
    patients.existing = true;
    await fillSetup(t, '1990-02-28', 'Dela Paz');
    await press(t, 'I agree to the privacy notice');
    await press(t, 'Save and continue');
    await press(t, 'I am a different person');
    expect(patients.saved, isNotNull, reason: 'saved; the database flags it for the admin');
    expect(patients.checks, 1);
  });

  testWidgets('if the check cannot run, registration still saves', (t) async {
    final patients = await openSetup(t);
    patients.failCheck = true;
    await fillSetup(t, '1990-02-28', 'Dela Paz');
    await press(t, 'I agree to the privacy notice');
    await press(t, 'Save and continue');
    expect(find.text('Possible existing record'), findsNothing);
    expect(patients.saved, isNotNull);
  });

  testWidgets('setup requires a guardian below 18', (t) async {
    final patients = await openSetup(t);
    await fillSetup(t, '${DateTime.now().year - 10}-01-01', 'Dela Paz');
    await press(t, 'I am the parent or guardian and I agree');
    await press(t, 'Save and continue');
    expect(find.text('Guardian name is required'), findsOneWidget);
    await type(t, 'Guardian name', 'Sample Guardian');
    await type(t, 'Guardian contact number', '09170000002');
    await press(t, 'Save and continue');
    expect(patients.saved!['guardian_name'], 'Sample Guardian');
    expect((patients.consentBy, patients.guardian), ('Sample Guardian', true));
  });

  testWidgets('admin approves a pending account with a role', (t) async {
    size(t);
    final staff = FakeStaff();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StaffAccountsScreen(repository: staff)),
      ),
    );
    await t.pumpAndSettle();
    await press(t, 'Approve');
    // No role is chosen beforehand: open the empty Role list.
    await t.tap(find.byType(DropdownMenuFormField<StaffRole>));
    await t.pumpAndSettle();
    await press(t, 'Health staff');
    await press(t, 'Approve account');
    expect(staff.approvedAs, StaffRole.healthWorker);
    expect(find.text('Role: Health staff'), findsOneWidget);
    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });

  test('login and number rules match the database', () {
    expect(Validators.username('09170000001'), isNotNull);
    expect(Validators.username('ab'), isNotNull);
    expect(Validators.username('a.b-c_1'), isNull);
    expect(Validators.contactNumber('049 501 2345'), isNull);
    expect(Validators.contactNumber('12345'), isNotNull);
    expect(cleanNumber('+63 917-000-0001'), '+639170000001');
    expect(authMessage(const AuthException('x', code: 'invalid_credentials')), 'Wrong login or password.');
  });

  testWidgets('on a phone, log in starts with the form; sign-up still says which step', (t) async {
    size(t, const Size(390, 844));
    await open(t, FakeSession(), Routes.login);
    // The title already says which site, so the extra coloured line is left out.
    expect(find.textContaining('Rural Health Unit of Luisiana, Laguna'), findsNothing);
    expect(t.getTopLeft(find.text('Patient log in').first).dy, lessThan(240));
    await open(t, FakeSession(), Routes.register);
    expect(find.textContaining('Step 1 of 3'), findsOneWidget);
  });
}
