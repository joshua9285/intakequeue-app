import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/data/repositories/sample_queue_fix_source.dart';
import 'package:intakequeue_app/data/repositories/sample_station_queue_source.dart';
import 'package:intakequeue_app/features/staff/exceptions/exceptions_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// A health worker assigned to Vital Signs only.
class _VitalSignsOnly extends SampleStationQueueSource {
  @override
  Future<Set<String>?> myStationIds() async => {'ST1'};
}

/// Another desk ended the disruption a moment before.
class _AlreadyEnded extends SampleQueueFixSource {
  @override
  Future<void> endDisruption(int id) async {
    await super.endDisruption(id);
    throw const QueueActionException('This disruption is already over');
  }
}

Future<void> _pump(
  WidgetTester tester, {
  StaffRole role = StaffRole.desk,
  SampleQueueFixSource? fixes,
  SampleStationQueueSource? stations,
}) async {
  tester.view.physicalSize = const Size(1400, 3400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(staffSession(role)),
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ExceptionsScreen(
            fixes: fixes ?? SampleQueueFixSource(),
            desk: SampleDeskSource(),
            stations: stations ?? SampleStationQueueSource(),
          ),
        ),
      ),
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

/// The card or row that holds [text].
Finder _rowOf(String text) => find.ancestor(of: find.text(text), matching: find.byType(Card)).first;

Future<void> _emergencyFor(WidgetTester tester, String name, String service) async {
  await tester.enterText(find.widgetWithText(TextField, 'Name'), name);
  await _tap(tester, find.text('Search'));
  await _tap(tester, find.textContaining(', Sample').first);
  await _tap(tester, find.widgetWithText(DropdownMenuFormField<String>, 'Service'));
  await _tap(tester, find.text(service).last);
  await _tap(tester, find.widgetWithText(FilledButton, 'Record emergency'));
}

void main() {
  testWidgets('health worker sees no Emergency and no Whole RHU', (tester) async {
    await _pump(tester, role: StaffRole.healthWorker, stations: _VitalSignsOnly());
    expect(find.text('Emergency'), findsNothing);
    expect(find.text('Patient left'), findsOneWidget);
    await _tap(tester, find.text('Start disruption'));
    await _tap(tester, find.byType(DropdownButtonFormField<String?>));
    expect(find.text('Whole RHU'), findsNothing);
    Finder item(String text) =>
        find.descendant(of: find.byType(DropdownMenuItem<String?>), matching: find.textContaining(text));
    expect(item('Vital Signs'), findsWidgets);
    expect(item('Pharmacy'), findsNothing);
  });

  testWidgets('desk records an emergency for a new patient', (tester) async {
    final fixes = SampleQueueFixSource();
    await _pump(tester, fixes: fixes);
    expect(find.text('Emergency'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'nobody');
    await _tap(tester, find.text('Search'));
    await _tap(tester, find.text('New patient'));
    await _tap(tester, find.text('The patient (or guardian) agrees'));
    await tester.enterText(_field('Last name'), 'Emergency');
    await tester.enterText(_field('First name'), 'Test');
    await tester.enterText(_field('Birthdate (YYYY-MM-DD)'), '1980-02-02');
    await _tap(tester, find.text('Male'));
    await _tap(tester, find.text('No phone'));
    await _tap(tester, find.widgetWithText(DropdownMenuFormField<String>, 'Barangay'));
    await _tap(tester, find.text('Zone 2').last);
    await _tap(tester, find.text('Save patient'));
    await _tap(tester, find.widgetWithText(DropdownMenuFormField<String>, 'Service'));
    await _tap(tester, find.text('Dental').last);
    await _tap(tester, find.widgetWithText(FilledButton, 'Record emergency'));
    expect(fixes.emergencyCalls, 1);
    expect(find.textContaining('served at once'), findsOneWidget);
    expect(find.text('Emergency finished'), findsOneWidget);
  });

  testWidgets('emergency finished closes it', (tester) async {
    await _pump(tester);
    await _emergencyFor(tester, 'patient 5', 'Dental');
    await _tap(tester, find.text('Emergency finished'));
    await tester.enterText(_field('Reason'), 'Treated and sent home');
    await _tap(tester, find.widgetWithText(FilledButton, 'Finish'));
    expect(find.text('Emergency finished'), findsNothing);
  });

  testWidgets('patient left asks for a reason and says remaining steps are cancelled', (tester) async {
    final fixes = SampleQueueFixSource();
    await _pump(tester, fixes: fixes);
    await tester.enterText(find.widgetWithText(TextField, 'Queue number'), 'a-001');
    await _tap(tester, find.widgetWithText(FilledButton, 'Find'));
    expect(find.text('Sample Patient 1'), findsOneWidget);
    expect(find.text('Their remaining steps are cancelled.'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Mark as left'));
    expect(find.text('A reason is required'), findsOneWidget);
    expect(fixes.visitById(1).status, 'active');
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Went home before consultation');
    await _tap(tester, find.widgetWithText(FilledButton, 'Mark as left'));
    expect(fixes.visitById(1).status, 'left');
    expect(find.textContaining('A-001 marked as left'), findsOneWidget);
  });

  testWidgets('start, change estimate and end a disruption', (tester) async {
    final fixes = SampleQueueFixSource();
    await _pump(tester, fixes: fixes);
    await _tap(tester, find.text('Start disruption'));
    await _tap(tester, find.text('Typhoon or flood'));
    expect(find.text('Service stopped due to typhoon. Please wait for staff.'), findsOneWidget);
    expect(
      find.text(
        'Bookings move later on their own. Bookings pushed past closing time are marked Please reschedule, '
        'so they do not become no-shows.',
      ),
      findsOneWidget,
    );
    await tester.enterText(_field('Expected minutes (optional)'), '60');
    await _tap(tester, find.widgetWithText(FilledButton, 'Start'));
    expect(find.text('Typhoon or flood'), findsOneWidget);
    final row = _rowOf('Typhoon or flood');
    expect(find.descendant(of: row, matching: find.text('Whole RHU')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Calling stopped')), findsOneWidget);

    await _tap(tester, find.descendant(of: row, matching: find.text('Change estimate')));
    await tester.enterText(_field('Minutes from now'), '30');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect((await fixes.openDisruptions()).where((d) => d.kind == 'typhoon_or_flood'), hasLength(1));

    await _tap(tester, find.descendant(of: _rowOf('Typhoon or flood'), matching: find.text('End')));
    await _tap(tester, find.widgetWithText(FilledButton, 'End disruption'));
    expect(find.text('Typhoon or flood'), findsNothing);
  });

  testWidgets('a refusal is shown and the list reloads', (tester) async {
    await _pump(tester, fixes: _AlreadyEnded());
    expect(find.text('Staff unavailable'), findsOneWidget);
    await _tap(tester, find.descendant(of: _rowOf('Staff unavailable'), matching: find.text('End')));
    await _tap(tester, find.widgetWithText(FilledButton, 'End disruption'));
    expect(find.text('This disruption is already over'), findsOneWidget);
    expect(find.text('Staff unavailable'), findsNothing);
  });

  testWidgets('pausing one station points to Station queues', (tester) async {
    await _pump(tester);
    expect(find.text('To pause one station, use Station queues.'), findsOneWidget);
  });
}
