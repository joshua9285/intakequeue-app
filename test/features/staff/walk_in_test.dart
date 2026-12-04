import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/features/staff/walk_in/walk_in_screen.dart';
import 'package:intakequeue_app/features/staff/widgets/card_check.dart';
import 'package:intakequeue_app/features/staff/widgets/door_panel.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<void> _pump(WidgetTester tester, SampleDeskSource source, {int? patientId}) async {
  tester.view.physicalSize = const Size(1400, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(staffSession(StaffRole.desk)),
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: WalkInScreen(source: source, patientId: patientId),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);
Finder _give() => find.widgetWithText(FilledButton, 'Give queue number');

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Opens the Service menu and picks [name].
Future<void> _service(WidgetTester tester, String name) async {
  await _tap(tester, find.widgetWithText(DropdownMenuFormField<String>, 'Service'));
  await _tap(tester, find.text(name).last);
}

Future<void> _pick(WidgetTester tester, String name) async {
  await tester.enterText(find.widgetWithText(TextField, 'Name'), name);
  await _tap(tester, find.text('Search'));
  await _tap(tester, find.textContaining(', Sample').first);
}

void main() {
  testWidgets('search comes before the new patient form', (tester) async {
    await _pump(tester, SampleDeskSource());
    expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
    expect(find.text('Save patient'), findsNothing);
    expect(find.text('New patient'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'nobody here');
    await _tap(tester, find.text('Search'));
    await _tap(tester, find.text('New patient'));
    expect(find.text('Save patient'), findsOneWidget);
  });

  testWidgets("only today's services are offered", (tester) async {
    await _pump(tester, SampleDeskSource());
    await _pick(tester, 'patient 5');
    await _tap(tester, find.widgetWithText(DropdownMenuFormField<String>, 'Service'));
    expect(find.text('Dental'), findsWidgets);
    expect(find.text('Family Planning'), findsNothing);
  });

  testWidgets('new patient: consent, details, then a number', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'walkin');
    await _tap(tester, find.text('Search'));
    await _tap(tester, find.text('New patient'));
    await _tap(tester, find.text('The patient (or guardian) agrees'));
    await tester.enterText(_field('Last name'), 'Walkin');
    await tester.enterText(_field('First name'), 'Test');
    await tester.enterText(_field('Birthdate (YYYY-MM-DD)'), '1990-01-01');
    await _tap(tester, find.text('Female'));
    await tester.enterText(_field('Contact number'), '09171234567');
    await _tap(tester, find.byType(DropdownMenuFormField<String>).first);
    await _tap(tester, find.text('Zone 1').last);
    await _tap(tester, find.text('Save patient'));
    expect(find.text('Walkin, Test'), findsOneWidget);
    await _service(tester, 'General Medicine / Consultation');
    await _tap(tester, _give());
    final door = find.byType(DoorPanel);
    expect(find.descendant(of: door, matching: find.text('A-001')), findsOneWidget);
    expect(find.descendant(of: door, matching: find.text('Go to Vital Signs')), findsOneWidget);
  });

  testWidgets('existing patient with an unchecked PWD card: number saved, PWD suggested', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source);
    await _pick(tester, 'patient 3');
    expect(find.text('Ask to see the card, then type its number.'), findsOneWidget);
    await tester.enterText(_field('PWD ID number'), '04-3412-000-0001234');
    await tester.pumpAndSettle();
    final pwdChip = find.ancestor(of: find.text('PWD').last, matching: find.byType(ChoiceChip));
    expect(find.descendant(of: pwdChip, matching: find.text('Suggested')), findsOneWidget);
    await _service(tester, 'Dental');
    await _tap(tester, _give());
    expect(source.patientById(3).pwdIdNo, '04-3412-000-0001234');
    expect(find.descendant(of: find.byType(DoorPanel), matching: find.text('Priority lane')), findsOneWidget);
  });

  testWidgets('a PWD ID number that is only a letter is refused and gives no PWD priority', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source);
    await _pick(tester, 'patient 3');
    await tester.enterText(_field('PWD ID number'), 'x');
    await tester.pumpAndSettle();
    final pwdChip = find.ancestor(of: find.text('PWD').last, matching: find.byType(ChoiceChip));
    expect(find.descendant(of: pwdChip, matching: find.text('Suggested')), findsNothing);
    await _service(tester, 'Dental');
    await _tap(tester, _give());
    expect(find.text('PWD ID number has at least 6 digits, like 04-3412-000-0001234'), findsOneWidget);
    expect(find.byType(DoorPanel), findsNothing);
    expect(source.patientById(3).pwdIdNo, isNot('x'));
  });

  test('the PWD ID rule', () {
    expect(CardCheck.pwdIdNumber('04-3412-000-0001234'), isNull);
    expect(CardCheck.pwdIdNumber('LUI 123456'), isNull);
    for (final bad in ['', 'x', 'PWD-0001', 'abcdefg', '1234#5678']) {
      expect(CardCheck.pwdIdNumber(bad), isNotNull, reason: bad);
    }
  });

  test('desk services come in name order', () async {
    final names = [for (final s in await SampleDeskSource().servicesToday()) s.name];
    expect(names, [...names]..sort());
    final all = [for (final s in await SampleDeskSource().services()) s.name];
    expect(all, [...all]..sort());
  });

  testWidgets('a patient sent from Check in skips the search', (tester) async {
    await _pump(tester, SampleDeskSource(), patientId: 1);
    expect(find.text('Patient 1, Sample'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Name'), findsNothing);
  });

  testWidgets('the button waits for a service', (tester) async {
    await _pump(tester, SampleDeskSource(), patientId: 5);
    expect(tester.widget<FilledButton>(_give()).onPressed, isNull);
    await _service(tester, 'Dental');
    expect(tester.widget<FilledButton>(_give()).onPressed, isNotNull);
  });

  testWidgets('tapping twice issues one number', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source, patientId: 5);
    await _service(tester, 'Dental');
    await tester.ensureVisible(_give());
    await tester.tap(_give());
    await tester.pump();
    await tester.tap(_give(), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(source.walkInCalls, 1);
  });

  testWidgets('walk-in limit refusal is shown', (tester) async {
    final source = SampleDeskSource()..walkInsFull = true;
    await _pump(tester, source, patientId: 5);
    await _service(tester, 'Dental');
    await _tap(tester, _give());
    expect(find.text('The walk-in limit for today is reached'), findsOneWidget);
    expect(find.byType(DoorPanel), findsNothing);
  });

  testWidgets('Next patient starts again from the search', (tester) async {
    await _pump(tester, SampleDeskSource(), patientId: 5);
    await _service(tester, 'Dental');
    await _tap(tester, _give());
    await _tap(tester, find.text('Next patient'));
    expect(find.widgetWithText(TextField, 'Name'), findsOneWidget);
    expect(find.byType(DoorPanel), findsNothing);
  });

  testWidgets('a new patient who is already registered: the desk uses the existing record', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'patient5');
    await _tap(tester, find.text('Search'));
    await _tap(tester, find.text('New patient'));
    await _tap(tester, find.text('The patient (or guardian) agrees'));
    await tester.enterText(_field('Last name'), 'Patient 5');
    await tester.enterText(_field('First name'), 'Sample');
    await tester.enterText(_field('Birthdate (YYYY-MM-DD)'), '1979-01-30');
    await _tap(tester, find.text('Female'));
    await tester.enterText(_field('Contact number'), '09171234567');
    await _tap(tester, find.byType(DropdownMenuFormField<String>).first);
    await _tap(tester, find.text('Zone 1').last);
    await _tap(tester, find.text('Save patient'));
    expect(find.text('Possible existing record'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('use-record-5')));
    expect(find.text('Patient 5, Sample'), findsOneWidget);
    expect(find.text('Save patient'), findsNothing);
    expect((await source.findPatients('sample patient')).length, 6);
  });
}
