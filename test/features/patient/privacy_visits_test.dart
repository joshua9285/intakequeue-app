import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/patient_portal.dart';
import 'package:intakequeue_app/data/repositories/patient_portal_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_patient_portal_source.dart';
import 'package:intakequeue_app/features/patient/privacy/privacy_requests_screen.dart';
import 'package:intakequeue_app/features/patient/visits/past_visits_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

class _NoVisits extends SamplePatientPortalSource {
  @override
  Future<List<PastVisit>> pastVisits() async => [];
}

class _Refuses extends SamplePatientPortalSource {
  @override
  Future<void> submitPrivacyRequest({
    required Person person,
    required String type,
    String? note,
    required Person holder,
  }) async => throw const PortalException('Give the data privacy consent before booking');
}

Future<void> open(WidgetTester t, PatientPortalSource source, String location) async {
  t.view.physicalSize = const Size(900, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: Routes.patientVisits,
        builder: (_, _) => Scaffold(body: PastVisitsScreen(source: source)),
      ),
      GoRoute(
        path: Routes.patientPrivacy,
        builder: (_, _) => Scaffold(body: PrivacyRequestsScreen(source: source)),
      ),
      GoRoute(
        path: Routes.patientBook,
        builder: (_, _) => const Scaffold(body: Text('BOOK PAGE')),
      ),
    ],
  );
  await t.pumpWidget(
    SessionScope(
      session: FakeSession(const SessionSnapshot.patient()),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> choose(WidgetTester t, String label, String entry) async {
  await t.ensureVisible(find.text(label).first);
  await t.tap(find.text(label).first, warnIfMissed: false);
  await t.pumpAndSettle();
  await t.tap(find.text(entry).last);
  await t.pumpAndSettle();
}

Future<void> tapButton(WidgetTester t, String label) async {
  final f = find.widgetWithText(FilledButton, label);
  await t.ensureVisible(f.first);
  await t.tap(f.first);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Past visits lists visits of the holder and the family, without clinical details', (t) async {
    await open(t, SamplePatientPortalSource(), Routes.patientVisits);
    expect(find.text('Past visits'), findsOneWidget);
    expect(find.textContaining('General Consultation'), findsOneWidget);
    expect(find.textContaining('Immunization'), findsOneWidget);
    expect(find.text('Completed'), findsNWidgets(2));
    expect(find.textContaining('not shown here'), findsOneWidget);
  });

  testWidgets('Past visits with no visits says so and offers to book', (t) async {
    await open(t, _NoVisits(), Routes.patientVisits);
    expect(find.textContaining('No visits yet'), findsOneWidget);
    await t.tap(find.text('Book an appointment'));
    await t.pumpAndSettle();
    expect(find.text('BOOK PAGE'), findsOneWidget);
  });

  testWidgets('Privacy: a request needs a type, then appears as Pending', (t) async {
    final source = SamplePatientPortalSource();
    await open(t, source, Routes.patientPrivacy);
    expect(find.text('You have not made a request.'), findsOneWidget);
    await tapButton(t, 'Send request');
    expect(find.text('Choose a request'), findsOneWidget);

    await choose(t, 'What do you want to ask? *', 'Correct my data');
    expect(find.textContaining('front desk helps you correct'), findsOneWidget);
    await tapButton(t, 'Send request');
    expect(find.text('Pending'), findsOneWidget);
    expect((await source.privacyRequests()).single.type, 'correct_data');
  });

  testWidgets('Privacy: deleting data asks for confirmation first', (t) async {
    final source = SamplePatientPortalSource();
    await open(t, source, Routes.patientPrivacy);
    await choose(t, 'What do you want to ask? *', 'Delete my data');
    await tapButton(t, 'Send request');
    expect(find.textContaining('cannot be undone'), findsWidgets);
    expect(await source.privacyRequests(), isEmpty);

    await t.tap(find.text('Go back'));
    await t.pumpAndSettle();
    expect(await source.privacyRequests(), isEmpty);

    await tapButton(t, 'Send request');
    await t.tap(find.widgetWithText(FilledButton, 'Send request').last);
    await t.pumpAndSettle();
    expect((await source.privacyRequests()).single.type, 'erase_data');
  });

  testWidgets('Privacy: when the database refuses, the reason is shown', (t) async {
    await open(t, _Refuses(), Routes.patientPrivacy);
    await choose(t, 'What do you want to ask? *', 'Get a copy of my data');
    await tapButton(t, 'Send request');
    expect(find.text('Give the data privacy consent before booking'), findsOneWidget);
  });
}
