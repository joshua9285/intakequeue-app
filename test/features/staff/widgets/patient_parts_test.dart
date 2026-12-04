import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/desk.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/features/staff/widgets/card_check.dart';
import 'package:intakequeue_app/features/staff/widgets/patient_finder.dart';
import 'package:intakequeue_app/features/staff/widgets/patient_form.dart';
import 'package:intakequeue_app/features/staff/widgets/priority_picker.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _fill(
  WidgetTester tester, {
  String birthdate = '1990-01-01',
  String? philhealth,
  String last = 'Walkin',
  String first = 'Test',
}) async {
  await tester.tap(find.text('The patient (or guardian) agrees'));
  await tester.enterText(_field('Last name'), last);
  await tester.enterText(_field('First name'), first);
  await tester.enterText(_field('Birthdate (YYYY-MM-DD)'), birthdate);
  await tester.tap(find.text('Female'));
  await tester.enterText(_field('Contact number'), '09171234567');
  await tester.tap(find.byType(DropdownMenuFormField<String>).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Zone 1').last);
  await tester.pumpAndSettle();
  if (philhealth != null) {
    await tester.tap(find.text('Member'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('PhilHealth number'), philhealth);
  }
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Save patient'));
  await tester.tap(find.text('Save patient'));
  await tester.pumpAndSettle();
}

/// The duplicate check cannot reach the server.
class _Offline extends SampleDeskSource {
  @override
  Future<List<DeskPatient>> findPatients(String name, {DateTime? birthdate}) async =>
      throw Exception('Could not reach the server');
}

void main() {
  group('patient finder', () {
    testWidgets('searches first; New patient appears only after a search', (tester) async {
      DeskPatient? picked;
      var wantsNew = false;
      await _pump(
        tester,
        PatientFinder(source: SampleDeskSource(), onPick: (p) => picked = p, onNew: () => wantsNew = true),
      );
      expect(find.text('New patient'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'patient 2');
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Patient 2, Sample'));
      expect(picked?.fullName, 'Sample Patient 2');
      await tester.tap(find.text('New patient'));
      expect(wantsNew, isTrue);
    });
  });

  group('patient form', () {
    testWidgets('consent is required before anything is saved', (tester) async {
      final source = SampleDeskSource();
      await _pump(tester, PatientForm(source: source, onSaved: (_) {}, onUseExisting: (_) {}));
      await _save(tester);
      expect(find.text('Read the notice and tick the box first'), findsOneWidget);
    });

    testWidgets('a new patient is saved with consent', (tester) async {
      final source = SampleDeskSource();
      DeskPatient? saved;
      await _pump(tester, PatientForm(source: source, onSaved: (p) => saved = p, onUseExisting: (_) {}));
      await _fill(tester);
      await _save(tester);
      expect(saved?.fullName, 'Test Walkin');
      expect(source.hasConsent(saved!.id), isTrue);
    });

    testWidgets('retry after a failed consent does not add a second patient', (tester) async {
      final source = SampleDeskSource()..failNextConsent = true;
      DeskPatient? saved;
      await _pump(tester, PatientForm(source: source, onSaved: (p) => saved = p, onUseExisting: (_) {}));
      await _fill(tester);
      final before = (await source.findPatients('walkin')).length;
      await _save(tester);
      expect(saved, isNull);
      expect(find.textContaining('Could not reach the server'), findsOneWidget);
      await _save(tester);
      expect(saved, isNotNull);
      expect((await source.findPatients('walkin')).length, before + 1);
      expect(source.hasConsent(saved!.id), isTrue);
    });

    testWidgets('no phone hides the contact number and still saves', (tester) async {
      final source = SampleDeskSource();
      DeskPatient? saved;
      await _pump(tester, PatientForm(source: source, onSaved: (p) => saved = p, onUseExisting: (_) {}));
      await _fill(tester);
      await tester.tap(find.text('No phone'));
      await tester.pumpAndSettle();
      expect(_field('Contact number'), findsNothing);
      await _save(tester);
      expect(saved?.contactNumber, isNull);
    });

    testWidgets('a minor needs a guardian', (tester) async {
      final now = DateTime.now();
      await _pump(tester, PatientForm(source: SampleDeskSource(), onSaved: (_) {}, onUseExisting: (_) {}));
      await _fill(tester, birthdate: '${now.year - 10}-01-01');
      await _save(tester);
      expect(find.text('Guardian name is required'), findsOneWidget);
    });

    testWidgets('PhilHealth number must have 12 digits', (tester) async {
      await _pump(tester, PatientForm(source: SampleDeskSource(), onSaved: (_) {}, onUseExisting: (_) {}));
      await _fill(tester, philhealth: '1234');
      await _save(tester);
      expect(find.text('PhilHealth number has 12 digits, like 12-345678901-2'), findsOneWidget);
    });
  });

  group('card check', () {
    testWidgets('asks to see an unchecked card', (tester) async {
      await _pump(
        tester,
        CardCheck(
          initial: const CardDetails(philhealthMembership: 'member'),
          showUncheckedHint: true,
          onChanged: (_) {},
        ),
      );
      expect(find.text('Ask to see the card, then type its number.'), findsOneWidget);
    });

    testWidgets('PWD shows its ID and disability type', (tester) async {
      CardDetails? last;
      await _pump(tester, CardCheck(initial: const CardDetails(), onChanged: (c) => last = c));
      expect(_field('PWD ID number'), findsNothing);
      await tester.tap(find.text('PWD'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('PWD ID number'), '04-3412-000-0001234');
      expect(last?.isPwd, isTrue);
      expect(last?.pwdIdNo, '04-3412-000-0001234');
    });
  });

  group('priority picker', () {
    const groups = [
      PriorityGroup(code: 'senior', label: 'Senior citizen', minAge: 60),
      PriorityGroup(code: 'pwd', label: 'PWD'),
      PriorityGroup(code: 'pregnant', label: 'Pregnant'),
    ];

    Future<String?> suggested(WidgetTester tester, {int? age, bool pwd = false}) async {
      String? chosen = 'unset';
      await _pump(tester, PriorityPicker(groups: groups, age: age, pwdChecked: pwd, onChanged: (v) => chosen = v));
      return chosen;
    }

    testWidgets('suggests senior at 60 and over', (tester) async {
      expect(await suggested(tester, age: 67), 'senior');
      expect(find.text('Suggested'), findsOneWidget);
    });

    testWidgets('suggests PWD once the card is checked', (tester) async {
      expect(await suggested(tester, age: 30, pwd: true), 'pwd');
    });

    testWidgets('never pre-selects pregnant; none by default', (tester) async {
      expect(await suggested(tester, age: 30), isNull);
      expect(find.text('Suggested'), findsNothing);
    });
  });

  group('possible existing record', () {
    // Sample Patient 3 is registered, born 1995-11-20.
    Future<void> sameAsPatient3(WidgetTester tester) =>
        _fill(tester, first: 'sample', last: ' PATIENT 3 ', birthdate: '1995-11-20');

    testWidgets('same name and birthdate: the desk can use the existing record', (tester) async {
      final source = SampleDeskSource();
      DeskPatient? saved, used;
      await _pump(tester, PatientForm(source: source, onSaved: (p) => saved = p, onUseExisting: (p) => used = p));
      await sameAsPatient3(tester);
      final before = (await source.findPatients('sample patient')).length;
      await _save(tester);
      expect(find.text('Possible existing record'), findsOneWidget);
      expect(find.text('Patient 3, Sample'), findsOneWidget);
      expect(find.textContaining('P-000003 · Born 20 Nov 1995'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('use-record-3')));
      await tester.pumpAndSettle();
      expect(used?.id, 3);
      expect(saved, isNull);
      expect((await source.findPatients('sample patient')).length, before);
    });

    testWidgets('a different person is saved as new, and is not asked twice', (tester) async {
      final source = SampleDeskSource()..failNextConsent = true;
      DeskPatient? saved;
      await _pump(tester, PatientForm(source: source, onSaved: (p) => saved = p, onUseExisting: (_) {}));
      await sameAsPatient3(tester);
      await _save(tester);
      await tester.tap(find.byKey(const Key('save-as-new')));
      await tester.pumpAndSettle();
      expect(saved, isNull); // the consent failed once
      await _save(tester);
      expect(find.text('Possible existing record'), findsNothing);
      expect(saved?.id, isNot(3));
      expect(saved?.fullName, 'sample PATIENT 3');
      expect(source.hasConsent(saved!.id), isTrue);
    });

    testWidgets('Back keeps the form, and saving again asks again', (tester) async {
      await _pump(tester, PatientForm(source: SampleDeskSource(), onSaved: (_) {}, onUseExisting: (_) {}));
      await sameAsPatient3(tester);
      await _save(tester);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Possible existing record'), findsNothing);
      expect(find.text('Save patient'), findsOneWidget);
      await _save(tester);
      expect(find.text('Possible existing record'), findsOneWidget);
    });

    testWidgets('same name but another birthdate is not a match', (tester) async {
      DeskPatient? saved;
      await _pump(tester, PatientForm(source: SampleDeskSource(), onSaved: (p) => saved = p, onUseExisting: (_) {}));
      await _fill(tester, first: 'Sample', last: 'Patient 3', birthdate: '1995-11-21');
      await _save(tester);
      expect(find.text('Possible existing record'), findsNothing);
      expect(saved?.fullName, 'Sample Patient 3');
    });

    testWidgets('a longer last name is not a match', (tester) async {
      DeskPatient? saved;
      await _pump(tester, PatientForm(source: SampleDeskSource(), onSaved: (p) => saved = p, onUseExisting: (_) {}));
      await _fill(tester, first: 'Sample', last: 'Patient', birthdate: '1995-11-20');
      await _save(tester);
      expect(find.text('Possible existing record'), findsNothing);
      expect(saved, isNotNull);
    });

    testWidgets('if the check cannot run, the patient is still saved', (tester) async {
      DeskPatient? saved;
      await _pump(tester, PatientForm(source: _Offline(), onSaved: (p) => saved = p, onUseExisting: (_) {}));
      await sameAsPatient3(tester);
      await _save(tester);
      expect(find.text('Possible existing record'), findsNothing);
      expect(saved, isNotNull);
    });
  });
}
