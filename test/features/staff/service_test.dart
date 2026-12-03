import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_profile.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_service_record_source.dart';
import 'package:intakequeue_app/features/staff/service/service_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// A health worker at [stations]; [diagnose] is the admin's "can enter diagnosis".
SessionSnapshot _worker(List<String> stations, {bool diagnose = false}) => SessionSnapshot.staff(
  StaffProfile(
    userId: 'id-nurse',
    username: 'nurse.test',
    fullName: 'Test Nurse',
    role: StaffRole.healthWorker,
    approvalStatus: 'approved',
    isActive: true,
    stationIds: stations,
    canEnterDiagnosis: diagnose,
  ),
);

/// Opens visit [visitId] at [station], with the station queue as a plain page to come back to.
Future<void> _open(
  WidgetTester tester,
  SampleServiceRecordSource source,
  SessionSnapshot session, {
  required String station,
  String visitId = '1014',
}) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/staff/station/$station/visit/$visitId',
    routes: [
      GoRoute(
        path: '/staff/station/:id',
        builder: (_, s) => Scaffold(body: Text('Queue ${s.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/staff/station/:id/visit/:visit',
        builder: (_, s) => Scaffold(
          body: ServiceScreen(source: source, stationId: s.pathParameters['id']!, visitId: s.pathParameters['visit']!),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(session),
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Finder _segment<T>(String label) => find.descendant(of: find.byType(SegmentedButton<T>), matching: find.text(label));

Future<void> _pickDiagnosis(WidgetTester tester, String name) async {
  await _tap(tester, find.byKey(const Key('diagnosis')));
  await _tap(tester, find.text(name).last);
}

void main() {
  testWidgets('the header shows the number, the patient and the route', (tester) async {
    await _open(tester, SampleServiceRecordSource(), _worker(['ST1']), station: 'ST1');
    expect(find.text('Serving a patient'), findsOneWidget);
    expect(find.text('A-014'), findsOneWidget);
    expect(find.text('Sample Patient 14'), findsOneWidget);
    expect(find.text('34 y · Female · Zone 3'), findsOneWidget);
    expect(find.text('Being served'), findsOneWidget);
    expect(find.text('Next: PhilHealth and Assessment, with the same queue number.'), findsOneWidget);
  });

  testWidgets('vital signs: a typing error is caught, then saved; a change asks for a reason', (tester) async {
    final source = SampleServiceRecordSource();
    await _open(tester, source, _worker(['ST1']), station: 'ST1');
    await tester.enterText(_field('Temperature (°C)'), '375');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save vital signs'));
    expect(find.text('Check the value: 30 to 45 °C'), findsOneWidget);

    await tester.enterText(_field('Temperature (°C)'), '36.5');
    await tester.enterText(_field('Upper (mmHg)'), '120');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save vital signs'));
    expect(find.text('Type both numbers, or neither'), findsOneWidget);

    await tester.enterText(_field('Lower (mmHg)'), '80');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save vital signs'));
    expect(find.text('Saved.'), findsOneWidget);
    expect((await source.record(1014, 'ST1')).vitals?.temperatureC, 36.5);

    await tester.enterText(_field('Pulse (per min)'), '72');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save change'));
    expect(find.text('Why change the saved record?'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Pulse was missed');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save change').last);
    expect(find.text('Saved.'), findsOneWidget);
    expect((await source.record(1014, 'ST1')).vitals?.pulse, 72);
  });

  testWidgets('consultation: finish needs the diagnosis; "no medicine" skips Pharmacy', (tester) async {
    final source = SampleServiceRecordSource();
    await _open(tester, source, _worker(['ST3'], diagnose: true), station: 'ST3');
    await _tap(tester, find.widgetWithText(FilledButton, 'Finish this station'));
    expect(find.text('Record the diagnosis category first'), findsOneWidget);

    await _pickDiagnosis(tester, 'Acute Febrile Illness');
    await _tap(tester, _segment<bool>('No'));
    expect(find.textContaining('Pharmacy is skipped when you finish'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save consultation'));
    expect(find.text('Saved.'), findsOneWidget);

    await _tap(tester, find.widgetWithText(FilledButton, 'Finish this station'));
    expect(find.text('Queue ST3'), findsOneWidget);
    final after = await source.record(1014, 'ST4');
    expect(after.visit.route.last.status, 'not_needed');
    expect(after.visit.status, 'completed');
    expect(after.consultation?.diagnosisId, 'M02');
  });

  testWidgets('finish warns when the form has values not saved', (tester) async {
    await _open(tester, SampleServiceRecordSource(), _worker(['ST1']), station: 'ST1');
    await tester.enterText(_field('Weight (kg)'), '60');
    await tester.pump();
    await _tap(tester, find.widgetWithText(FilledButton, 'Finish this station'));
    expect(find.text('Finish without saving?'), findsOneWidget);
    await _tap(tester, find.text('Back'));
    expect(find.text('Serving a patient'), findsOneWidget);
  });

  testWidgets('a health worker who may not diagnose gets no consultation form and no referral', (tester) async {
    await _open(tester, SampleServiceRecordSource(), _worker(['ST3']), station: 'ST3');
    expect(find.textContaining('Only health professionals allowed to diagnose'), findsOneWidget);
    expect(find.text('Refer elsewhere'), findsNothing);
  });

  testWidgets('the front desk sees the route but no clinical form', (tester) async {
    await _open(tester, SampleServiceRecordSource(), staffSession(StaffRole.desk), station: 'ST1');
    expect(find.textContaining('Clinical records are entered by the health staff'), findsOneWidget);
    expect(find.text('Save vital signs'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Finish this station')).onPressed, isNotNull);
  });

  testWidgets('refer elsewhere ends the visit and cancels the stations ahead', (tester) async {
    final source = SampleServiceRecordSource();
    await _open(tester, source, _worker(['ST3'], diagnose: true), station: 'ST3');
    await _tap(tester, find.text('Refer elsewhere'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Referred to'), 'District hospital');
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Needs an X-ray');
    await _tap(tester, find.text('Refer and end visit'));
    expect(find.text('Queue ST3'), findsOneWidget);
    final after = await source.record(1014, 'ST3');
    expect(after.visit.status, 'referred');
    expect(after.visit.route.last.status, 'cancelled');
  });

  testWidgets('another service adds its stations to the route, same number', (tester) async {
    final source = SampleServiceRecordSource();
    await _open(tester, source, _worker(['ST4']), station: 'ST4');
    await _tap(tester, find.text('Add another service'));
    await _tap(tester, find.widgetWithText(DropdownMenuFormField<String>, 'Service'));
    await _tap(tester, find.text('K · Laboratory').last);
    await _tap(tester, find.text('Add service'));
    expect(find.textContaining('Laboratory added. Its stations joined the route'), findsOneWidget);
    // Consultation again; PhilHealth and assessment is done once per visit.
    expect(find.text('3. Consultation'), findsNWidgets(2));
    expect(find.text('2. PhilHealth and Assessment'), findsOneWidget);
  });

  testWidgets('pharmacy records that medicine was given', (tester) async {
    final source = SampleServiceRecordSource();
    await _open(tester, source, _worker(['ST4']), station: 'ST4');
    await _tap(tester, _segment<bool>('Yes'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Saved.'), findsOneWidget);
    expect((await source.record(1014, 'ST4')).medicineGiven, isTrue);
  });

  testWidgets('an address without a visit number says so', (tester) async {
    await _open(tester, SampleServiceRecordSource(), _worker(['ST1']), station: 'ST1', visitId: 'abc');
    expect(find.textContaining('This address does not name a visit.'), findsOneWidget);
    await _tap(tester, find.text('Back to the queue'));
    expect(find.text('Queue ST1'), findsOneWidget);
  });
}
