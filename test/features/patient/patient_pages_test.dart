import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/core/utils/formatting.dart';
import 'package:intakequeue_app/core/utils/validators.dart';
import 'package:intakequeue_app/data/models/new_account.dart';
import 'package:intakequeue_app/data/models/patient_portal.dart';
import 'package:intakequeue_app/data/repositories/patient_portal_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_my_queue_source.dart';
import 'package:intakequeue_app/data/repositories/sample_patient_portal_source.dart';
import 'package:intakequeue_app/features/patient/appointments/appointments_screen.dart';
import 'package:intakequeue_app/features/patient/booking/book_appointment_screen.dart';
import 'package:intakequeue_app/features/patient/dashboard/patient_dashboard_screen.dart';
import 'package:intakequeue_app/features/patient/family/family_member_screen.dart';
import 'package:intakequeue_app/features/patient/family/family_screen.dart';
import 'package:intakequeue_app/features/patient/profile/profile_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/person_fields.dart';

/// A sample source whose booking the database "refuses", to see the reason on screen.
class _Refuses extends SamplePatientPortalSource {
  @override
  Future<AppointmentItem> book({
    required Person person,
    required String serviceId,
    required String purposeCode,
    required SlotOption slot,
    required DateTime date,
    String? details,
  }) async => throw const PortalException('That time slot was just filled. Please choose another one.');
}

/// A source that cannot be reached.
class _Down extends SamplePatientPortalSource {
  @override
  Future<List<Person>> family() async => throw Exception('offline');
}

/// The sample RHU open every day, so the first open day is always today. The page shows an estimated turn for
/// today only, and the sample RHU is closed on Saturday and Sunday: without this the test failed on weekends.
class _OpenEveryDay extends SamplePatientPortalSource {
  @override
  Future<BookingCatalog> catalog() async {
    final c = await super.catalog();
    return BookingCatalog(services: c.services, purposes: c.purposes, windowDays: c.windowDays);
  }
}

Widget _app(PatientPortalSource source, String location, {ThemeData? theme, FakeSession? session}) {
  Widget page(Widget child) => Scaffold(body: child);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: Routes.patient,
        builder: (_, _) => page(PatientDashboardScreen(portal: source, myQueue: const SampleMyQueueSource())),
      ),
      GoRoute(
        path: Routes.patientBook,
        builder: (_, _) => page(BookAppointmentScreen(source: source)),
      ),
      GoRoute(
        path: Routes.patientAppointments,
        builder: (_, _) => page(AppointmentsScreen(source: source)),
      ),
      GoRoute(
        path: Routes.patientFamily,
        builder: (_, _) => page(FamilyScreen(source: source)),
      ),
      GoRoute(
        path: Routes.patientFamilyNew,
        builder: (_, _) => page(FamilyMemberScreen(source: source)),
      ),
      GoRoute(
        path: '/patient/family/:patientId',
        builder: (_, s) =>
            page(FamilyMemberScreen(source: source, patientId: int.tryParse(s.pathParameters['patientId']!))),
      ),
      GoRoute(
        path: Routes.patientProfile,
        builder: (_, _) => page(ProfileScreen(source: source)),
      ),
      GoRoute(path: Routes.patientQueue, builder: (_, _) => page(const Text('QUEUE PAGE'))),
      GoRoute(path: Routes.patientPrivacy, builder: (_, _) => page(const Text('PRIVACY PAGE'))),
    ],
  );
  return SessionScope(
    session: session ?? FakeSession(const SessionSnapshot.patient()),
    child: MaterialApp.router(theme: theme ?? AppTheme.light, routerConfig: router),
  );
}

Future<void> _open(
  WidgetTester tester,
  String location, {
  PatientPortalSource? source,
  Size size = const Size(420, 1000),
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(source ?? SamplePatientPortalSource(), location, theme: theme));
  await tester.pumpAndSettle();
}

/// Opens a dropdown by its label and picks one entry.
Future<void> _choose(WidgetTester tester, String label, String entry) async {
  await tester.ensureVisible(find.text(label).first);
  // The label sits over the text field; the tap still opens the menu.
  await tester.tap(find.text(label).first, warnIfMissed: false);
  await tester.pumpAndSettle();
  await tester.tap(find.text(entry).last);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  final f = find.text(text).first;
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Taps a button by its label (a section title can have the same words).
Future<void> _tapButton(WidgetTester tester, String label) async {
  final f = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Opens a folded part of the Account page by its button (the form is hidden until then).
Future<void> _unfold(WidgetTester tester, String label) => _tap(tester, label);

/// Chooses the first open day offered as a button.
Future<void> _pickFirstDay(WidgetTester tester) async {
  final day = find.byKey(const ValueKey('open-day-0'));
  await tester.ensureVisible(day);
  await tester.tap(day);
  await tester.pumpAndSettle();
}

void main() {
  group('models', () {
    test('Fmt.clock writes a database time as 12-hour', () {
      expect(Fmt.clock('09:00'), '9:00 AM');
      expect(Fmt.clock('13:30:00'), '1:30 PM');
      expect(Fmt.clock('00:05'), '12:05 AM');
      expect(Fmt.clock('12:00:00'), '12:00 PM');
    });

    test('closed weekdays, holidays, past days and days beyond the window are not open', () {
      const catalog = BookingCatalog(
        services: [],
        purposes: [],
        windowDays: 10,
        closedWeekdays: {6, 7},
        closedDates: {'2026-12-08'},
      );
      final today = DateTime(2026, 12, 2); // a Wednesday
      expect(catalog.isOpenDate(DateTime(2026, 12, 2), today), isTrue);
      expect(catalog.isOpenDate(DateTime(2026, 12, 1), today), isFalse);
      expect(catalog.isOpenDate(DateTime(2026, 12, 5), today), isFalse); // Saturday
      expect(catalog.isOpenDate(DateTime(2026, 12, 8), today), isFalse); // holiday
      expect(catalog.isOpenDate(DateTime(2026, 12, 11), today), isTrue);
      expect(catalog.isOpenDate(DateTime(2026, 12, 14), today), isFalse); // beyond 10 days
    });

    test('a person under 18 is a minor; adults show "Adult"', () {
      final today = DateTime(2026, 12, 2);
      Person born(int y) => Person(
        id: 1,
        patientNo: 'P-1',
        firstName: 'A',
        lastName: 'B',
        relationship: 'child',
        birthdate: DateTime(y, 12, 3),
      );
      expect(born(2008).ageOn(today), 17); // birthday tomorrow
      expect(born(2008).isMinorOn(today), isTrue);
      expect(born(2008).ageGroupOn(today), 'Below 18');
      expect(born(2000).ageGroupOn(today), 'Adult');
    });

    test('the status words and which bookings can be changed', () {
      AppointmentItem item(String status, {bool move = false}) => AppointmentItem(
        id: 1,
        referenceNo: 'IQ-000001',
        patientId: 1,
        personName: 'Ana',
        serviceId: 'S01',
        serviceName: 'Consultation',
        date: rhuToday(),
        startsAt: '09:00',
        status: status,
        needsReschedule: move,
      );
      expect(item('booked').statusLabel, 'Booked');
      expect(item('booked', move: true).statusLabel, 'Please reschedule');
      expect(item('no_show').statusLabel, 'No-show');
      expect(item('booked').canChange, isTrue);
      expect(item('checked_in').canChange, isFalse);
      expect(item('checked_in').isUpcoming, isTrue);
      expect(item('cancelled').isUpcoming, isFalse);
    });

    test('mobile numbers are stored as +639 and dates must be real', () {
      expect(toLoginMobile('0917 000 0001'), '+639170000001');
      expect(toLoginMobile('+639170000001'), '+639170000001');
      expect(Validators.parseDate('2020-02-29'), isNotNull);
      expect(Validators.parseDate('2021-02-29'), isNull);
      expect(Validators.parseDate('1/2/2020'), isNull);
    });
  });

  group('Home', () {
    testWidgets('greets the account holder and shows today, the next booking and the family switcher', (tester) async {
      await _open(tester, Routes.patient);
      expect(find.text('Hello, Ana'), findsOneWidget);
      expect(find.text('My queue today'), findsOneWidget);
      expect(find.text('A-016'), findsOneWidget);
      expect(find.text('Upcoming appointments'), findsOneWidget);
      expect(find.text('Everyone'), findsOneWidget);
      expect(find.text('Mika'), findsOneWidget);
      expect(find.textContaining('No text messages are sent'), findsOneWidget);
    });

    testWidgets('a visit the RHU had to move asks for a new day and opens My appointments', (tester) async {
      await _open(tester, Routes.patient);
      expect(find.textContaining('The RHU had to move a visit:'), findsOneWidget);
      await _tap(tester, 'Reschedule');
      expect(find.text('My appointments'), findsWidgets);
      expect(find.text('Upcoming'), findsOneWidget);
    });

    testWidgets('the family switcher shows one member at a time', (tester) async {
      await _open(tester, Routes.patient);
      await _tap(tester, 'Mika');
      expect(find.text('No upcoming appointments.'), findsOneWidget);
      await _tap(tester, 'Everyone');
      expect(find.text('General Medicine / Consultation'), findsWidgets);
    });

    testWidgets('with nothing booked it says so and offers to book', (tester) async {
      await _open(tester, Routes.patient, source: SamplePatientPortalSource(withAppointments: false));
      expect(find.text('No appointments yet.'), findsOneWidget);
      expect(find.text('Book an appointment'), findsWidgets);
    });

    testWidgets('shows the reason and a Try again button when it cannot load', (tester) async {
      await _open(tester, Routes.patient, source: _Down());
      expect(find.textContaining('could not be loaded'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('quick links go to the other pages', (tester) async {
      await _open(tester, Routes.patient);
      await _tap(tester, 'Privacy requests');
      expect(find.text('PRIVACY PAGE'), findsOneWidget);
    });
  });

  group('Book', () {
    testWidgets('asks who it is for before going on', (tester) async {
      await _open(tester, Routes.patientBook);
      expect(find.text('Step 1 of 4: Patient'), findsOneWidget);
      await _tap(tester, 'Continue');
      expect(find.text('Choose who the appointment is for.'), findsOneWidget);
      expect(find.text('Step 1 of 4: Patient'), findsOneWidget);
    });

    testWidgets('goes from patient to purpose, day and time, review, and a reference number', (tester) async {
      await _open(tester, Routes.patientBook, source: _OpenEveryDay());
      await _tap(tester, 'Mika Reyes');
      await _tap(tester, 'Continue');
      expect(find.text('Step 2 of 4: Purpose of visit'), findsOneWidget);

      await _tap(tester, 'Continue');
      expect(find.text('Choose why you are visiting.'), findsOneWidget);

      await _choose(tester, 'Purpose of the visit', 'Vaccination of a baby');
      expect(find.text('Immunization of Babies'), findsWidgets); // the suggested service
      expect(find.textContaining('Routine vaccines'), findsOneWidget);
      await _tap(tester, 'Continue');
      expect(find.text('Step 3 of 4: Day and time'), findsOneWidget);

      await _tap(tester, 'Continue');
      expect(find.text('Choose a time slot.'), findsOneWidget);
      await _pickFirstDay(tester);
      expect(find.textContaining('(full)'), findsOneWidget); // 8:00 has no seats left
      await _tap(tester, '9:00 AM to 10:00 AM (3 left)');
      // The first open day is today only on a weekday (the sample RHU is closed Saturday and Sunday).
      // A turn to the minute is shown for today only, so on a weekend the picker shows no estimate.
      if (rhuToday().weekday <= 5) {
        expect(find.textContaining('Estimated turn: 9:24 AM'), findsOneWidget);
      } else {
        expect(find.textContaining('Estimated turn'), findsNothing);
      }
      await _tap(tester, 'Continue');

      expect(find.text('Step 4 of 4: Review'), findsOneWidget);
      expect(find.text('Mika Reyes'), findsOneWidget);
      expect(find.text('Vaccination of a baby'), findsOneWidget);
      expect(find.text('RHU Luisiana'), findsOneWidget);
      await _tap(tester, 'Confirm appointment');

      expect(find.text('You are booked'), findsOneWidget);
      expect(find.textContaining('IQ-'), findsWidgets);
      expect(find.text('Bring this reference number'), findsOneWidget);
      expect(find.text('Show it at the front desk. Take a screenshot or write it down.'), findsOneWidget);
      expect(find.textContaining('My queue shows it'), findsOneWidget);
      expect(find.text('My appointments'), findsOneWidget);
    });

    testWidgets('an urgent purpose shows the come-at-once message', (tester) async {
      await _open(tester, Routes.patientBook);
      await _tap(tester, 'Ana Reyes');
      await _tap(tester, 'Continue');
      await _choose(tester, 'Purpose of the visit', 'Animal bite, new');
      expect(find.textContaining('Come to the RHU now'), findsOneWidget);
    });

    testWidgets('a purpose that asks for details needs them', (tester) async {
      await _open(tester, Routes.patientBook);
      await _tap(tester, 'Ana Reyes');
      await _tap(tester, 'Continue');
      await _choose(tester, 'Purpose of the visit', 'Other illness or body pain');
      await _tap(tester, 'Continue');
      expect(find.text('Please tell us a little about the reason.'), findsOneWidget);
    });

    testWidgets('shows the database reason when the booking is refused and keeps the choices', (tester) async {
      await _open(tester, Routes.patientBook, source: _Refuses());
      await _tap(tester, 'Ana Reyes');
      await _tap(tester, 'Continue');
      await _choose(tester, 'Purpose of the visit', 'Check-up / consultation');
      await _tap(tester, 'Continue');
      await _pickFirstDay(tester);
      await _tap(tester, '10:00 AM to 11:00 AM (5 left)');
      await _tap(tester, 'Continue');
      await _tap(tester, 'Confirm appointment');
      expect(find.text('That time slot was just filled. Please choose another one.'), findsOneWidget);
      expect(find.text('Step 4 of 4: Review'), findsOneWidget);
    });

    testWidgets('Back returns to the previous step', (tester) async {
      await _open(tester, Routes.patientBook);
      await _tap(tester, 'Ana Reyes');
      await _tap(tester, 'Continue');
      await _tap(tester, 'Back');
      expect(find.text('Step 1 of 4: Patient'), findsOneWidget);
    });
  });

  group('My appointments', () {
    testWidgets('lists upcoming and past bookings with their status', (tester) async {
      await _open(tester, Routes.patientAppointments);
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('Past'), findsOneWidget);
      expect(find.text('Booked'), findsOneWidget);
      expect(find.text('Please reschedule'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Reschedule'), findsNWidgets(2));
    });

    testWidgets('past bookings have no actions', (tester) async {
      await _open(tester, Routes.patientAppointments);
      // Two upcoming bookings can be changed; the two past ones cannot.
      expect(find.text('Cancel'), findsNWidgets(2));
    });

    testWidgets('cancelling asks first, then shows the booking as cancelled', (tester) async {
      await _open(tester, Routes.patientAppointments);
      await _tap(tester, 'Cancel');
      expect(find.text('Cancel IQ-000123?'), findsOneWidget);
      await _tap(tester, 'Keep appointment');
      expect(find.text('Cancelled'), findsOneWidget);

      await _tap(tester, 'Cancel');
      await _tap(tester, 'Cancel appointment');
      expect(find.text('IQ-000123 was cancelled.'), findsOneWidget);
      expect(find.text('Cancelled'), findsNWidgets(2));
    });

    testWidgets('rescheduling needs a new slot and keeps the reference number', (tester) async {
      await _open(tester, Routes.patientAppointments);
      await tester.tap(find.text('Reschedule').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('The reference number stays the same'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Move booking')).onPressed, isNull);
      await _pickFirstDay(tester);
      await _tap(tester, '10:00 AM to 11:00 AM (5 left)');
      await _tap(tester, 'Move booking');
      expect(find.textContaining('was moved to'), findsOneWidget);
    });

    testWidgets('a closed slot shows the reason in a strong alert', (tester) async {
      await _open(tester, Routes.patientAppointments);
      expect(find.text('The RHU closed this slot. Please choose another time.'), findsOneWidget);
    });

    testWidgets('with no bookings it says so', (tester) async {
      await _open(tester, Routes.patientAppointments, source: SamplePatientPortalSource(withAppointments: false));
      expect(find.textContaining('No appointments yet'), findsOneWidget);
    });
  });

  group('Family', () {
    testWidgets('lists everyone under the login with relationship, age group and patient number', (tester) async {
      await _open(tester, Routes.patientFamily);
      expect(find.text('Ana Reyes'), findsOneWidget);
      expect(find.text('Myself · Adult'), findsOneWidget);
      expect(find.text('Mika Reyes'), findsOneWidget);
      expect(find.text('Child · Below 18'), findsOneWidget);
      expect(find.text('Patient number P-000002'), findsOneWidget);
    });

    testWidgets('declining the privacy notice saves nothing', (tester) async {
      await _open(tester, Routes.patientFamilyNew);
      expect(find.text('Privacy notice'), findsOneWidget);
      expect(find.text('First name'), findsNothing);
      await _tap(tester, 'I do not agree');
      expect(find.textContaining('Nothing was saved'), findsOneWidget);
    });

    testWidgets('adding a member: consent first, then basic information with a guardian for a minor', (tester) async {
      final source = SamplePatientPortalSource();
      await _open(tester, Routes.patientFamily, source: source);
      await _tap(tester, 'Add a family member');
      await _tap(tester, 'I agree on their behalf');
      expect(find.text('Relationship to you'), findsOneWidget);

      await _tap(tester, 'Save family member');
      expect(find.text('Relationship is required'), findsOneWidget);
      expect(find.text('First name is required'), findsOneWidget);

      await _choose(tester, 'Relationship to you', 'Child');
      await tester.enterText(find.widgetWithText(TextFormField, 'Last name'), 'Reyes');
      await tester.enterText(find.widgetWithText(TextFormField, 'First name'), 'Nico');
      final today = rhuToday();
      await enterBirthdate(tester, '${today.year - 5}-01-15');
      // Below 18: the guardian is filled in from the account holder.
      expect(find.text('A parent or guardian is required below 18.'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'Guardian name'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'Guardian name')).controller!.text,
        'Ana Reyes',
      );
      await chooseSex(tester, 'Male');
      await _choose(tester, 'Barangay', 'Zone 2');
      await _tap(tester, 'Save family member');

      expect(find.text('Family member added.'), findsOneWidget);
      expect(find.text('Nico Reyes'), findsOneWidget);
      expect((await source.family()).length, 3);
    });

    testWidgets('editing a member shows the details and the verification note, then saves', (tester) async {
      final source = SamplePatientPortalSource();
      await _open(tester, Routes.patientFamily, source: source);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit family member'), findsOneWidget);
      expect(find.textContaining('may need front-desk verification'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'First name')).controller!.text, 'Mika');
      await tester.enterText(find.widgetWithText(TextFormField, 'First name'), 'Mikaela');
      await _tap(tester, 'Save changes');
      expect(find.text('Changes saved.'), findsOneWidget);
      expect(find.text('Mikaela Reyes'), findsOneWidget);
    });

    testWidgets('editing yourself from the family list goes to Account', (tester) async {
      await _open(tester, Routes.patientFamily);
      await _tap(tester, 'Edit my profile');
      expect(find.text('Account and profile'), findsOneWidget);
    });
  });

  group('Account', () {
    testWidgets('shows basic information, login settings and links', (tester) async {
      await _open(tester, Routes.patientProfile);
      expect(find.text('Patient number P-000001'), findsOneWidget);
      // Folded: a short summary first, the form only when asked for.
      expect(find.textContaining('born '), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'First name'), findsNothing);
      await _unfold(tester, 'Change my information');
      await _unfold(tester, 'Change login settings');
      expect(tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'First name')).controller!.text, 'Ana');
      expect(find.text('ana.sample@example.com'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(find.widgetWithText(TextFormField, 'Username (optional)')).controller!.text,
        'ana.sample',
      );
      // The database stores +639...; the person sees 09...
      expect(
        tester
            .widget<TextFormField>(find.widgetWithText(TextFormField, 'Login mobile number (optional)'))
            .controller!
            .text,
        '09170000001',
      );
      expect(find.text('Family members'), findsOneWidget);
      expect(find.text('Privacy requests'), findsOneWidget);
      expect(find.text('Log out'), findsOneWidget);
    });

    testWidgets('saving basic information checks the same rules as registration', (tester) async {
      await _open(tester, Routes.patientProfile);
      await _unfold(tester, 'Change my information');
      await tester.enterText(find.widgetWithText(TextFormField, 'First name'), '');
      await _tap(tester, 'Save changes');
      expect(find.text('First name is required'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'First name'), 'Anna');
      await _tap(tester, 'Save changes');
      expect(find.text('Your information was saved.'), findsOneWidget);
    });

    testWidgets('login settings check the username and mobile number', (tester) async {
      await _open(tester, Routes.patientProfile);
      await _unfold(tester, 'Change login settings');
      await tester.enterText(find.widgetWithText(TextFormField, 'Username (optional)'), '1bad');
      await tester.enterText(find.widgetWithText(TextFormField, 'Login mobile number (optional)'), '123');
      await _tap(tester, 'Save login settings');
      expect(find.textContaining('Start with a letter'), findsOneWidget);
      expect(find.text('Use 09XXXXXXXXX or +639XXXXXXXXX'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Username (optional)'), 'ana.new');
      await tester.enterText(find.widgetWithText(TextFormField, 'Login mobile number (optional)'), '09171234567');
      await _tap(tester, 'Save login settings');
      expect(find.text('Login settings saved.'), findsOneWidget);
    });

    testWidgets('the password needs 8 characters and must be typed twice the same', (tester) async {
      await _open(tester, Routes.patientProfile);
      await _unfold(tester, 'Change password');
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'short');
      await tester.enterText(find.widgetWithText(TextFormField, 'Type it again'), 'other');
      await _tapButton(tester, 'Change password');
      expect(find.text('Use at least 8 characters'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'onlyletters');
      await _tapButton(tester, 'Change password');
      expect(find.text('Use at least one letter and one number'), findsOneWidget);
      expect(find.text('The two passwords do not match'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, 'Current password'), 'old-password1');
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'longenough1');
      await tester.enterText(find.widgetWithText(TextFormField, 'Type it again'), 'longenough1');
      await _tapButton(tester, 'Change password');
      expect(find.text('Your password was changed.'), findsOneWidget);
    });

    testWidgets('the current password is required and must be correct', (tester) async {
      await _open(tester, Routes.patientProfile);
      await _unfold(tester, 'Change password');
      await tester.enterText(find.widgetWithText(TextFormField, 'New password'), 'longenough1');
      await tester.enterText(find.widgetWithText(TextFormField, 'Type it again'), 'longenough1');
      await _tapButton(tester, 'Change password');
      expect(find.text('Type your current password'), findsOneWidget);
      expect(find.text('Your password was changed.'), findsNothing);

      await tester.enterText(find.widgetWithText(TextFormField, 'Current password'), 'wrong-password');
      await _tapButton(tester, 'Change password');
      expect(find.text('Your current password is not correct.'), findsOneWidget);
      expect(find.text('Your password was changed.'), findsNothing);
    });

    testWidgets('Log out ends the session', (tester) async {
      final session = FakeSession(const SessionSnapshot.patient());
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(SamplePatientPortalSource(), Routes.patientProfile, session: session));
      await tester.pumpAndSettle();
      await _tap(tester, 'Log out');
      expect(session.snapshot.kind, isNot(UserKind.guest));
      await tester.tap(find.byKey(const Key('confirm-log-out')));
      await tester.pumpAndSettle();
      expect(session.snapshot.kind, UserKind.guest);
    });
  });

  group('every page fits', () {
    final pages = {
      'Home': Routes.patient,
      'Book': Routes.patientBook,
      'My appointments': Routes.patientAppointments,
      'Family': Routes.patientFamily,
      'Add a family member': Routes.patientFamilyNew,
      'Account': Routes.patientProfile,
    };
    for (final entry in pages.entries) {
      testWidgets('${entry.key} at 360 px, in light and dark, and wide', (tester) async {
        for (final size in [const Size(360, 800), const Size(1200, 800)]) {
          for (final theme in [AppTheme.light, AppTheme.dark]) {
            await _open(tester, entry.value, size: size, theme: theme);
            expect(tester.takeException(), isNull, reason: '${entry.key} at $size');
          }
        }
      });
    }
  });
}
