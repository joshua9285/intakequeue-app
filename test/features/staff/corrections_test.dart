import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_queue_fix_source.dart';
import 'package:intakequeue_app/features/staff/corrections/corrections_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<void> _pump(WidgetTester tester, {StaffRole role = StaffRole.desk, SampleQueueFixSource? fixes}) async {
  tester.view.physicalSize = const Size(1400, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(staffSession(role)),
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: CorrectionsScreen(fixes: fixes ?? SampleQueueFixSource())),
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

Future<void> _find(WidgetTester tester, String label) async {
  await tester.enterText(find.widgetWithText(TextField, 'Queue number'), label);
  await _tap(tester, find.widgetWithText(FilledButton, 'Find'));
}

Finder _step(int entryId) => find.byKey(ValueKey('step-$entryId'));

void main() {
  testWidgets("finds today's visit by queue number", (tester) async {
    await _pump(tester);
    await _find(tester, 'a-001');
    expect(find.text('A-001 · Sample Patient 1'), findsOneWidget);
    expect(find.descendant(of: _step(11), matching: find.textContaining('Vital Signs')), findsOneWidget);
    expect(find.descendant(of: _step(13), matching: find.text('Waiting')), findsOneWidget);
  });

  testWidgets('an unknown number says so', (tester) async {
    await _pump(tester);
    await _find(tester, 'z-999');
    expect(find.textContaining('No visit Z-999'), findsOneWidget);
  });

  testWidgets('put back a skipped step, history shows it', (tester) async {
    final fixes = SampleQueueFixSource();
    await _pump(tester, fixes: fixes);
    await _find(tester, 'A-002');
    expect(find.descendant(of: _step(21), matching: find.text('Skipped')), findsOneWidget);
    await _tap(tester, find.descendant(of: _step(21), matching: find.text('Put back in its original place')));
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Skipped by mistake');
    await _tap(tester, find.widgetWithText(FilledButton, 'Put back'));
    expect(find.descendant(of: _step(21), matching: find.text('Waiting')), findsOneWidget);
    expect(find.text('Skipped by mistake'), findsOneWidget);
    expect(fixes.visitById(2).steps.first.status, 'waiting');
  });

  testWidgets('reopen a completed step asks for a reason', (tester) async {
    await _pump(tester);
    await _find(tester, 'A-001');
    await _tap(tester, find.descendant(of: _step(12), matching: find.text('Reopen this step')));
    await _tap(tester, find.widgetWithText(FilledButton, 'Reopen'));
    expect(find.text('A reason is required'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Blood pressure not recorded');
    await _tap(tester, find.widgetWithText(FilledButton, 'Reopen'));
    expect(find.descendant(of: _step(12), matching: find.text('Waiting')), findsOneWidget);
  });

  testWidgets('only admins pick an earlier date', (tester) async {
    await _pump(tester);
    expect(find.text('Earlier date'), findsNothing);
    await _pump(tester, role: StaffRole.admin);
    expect(find.text('Earlier date'), findsOneWidget);
  });

  testWidgets('refusal shown', (tester) async {
    await _pump(tester);
    await _find(tester, 'A-001');
    await _tap(tester, find.descendant(of: _step(11), matching: find.text('Reopen this step')));
    await tester.enterText(find.widgetWithText(TextFormField, 'Reason'), 'Wrong patient called');
    await _tap(tester, find.widgetWithText(FilledButton, 'Reopen'));
    expect(find.text('The next station already called this patient'), findsOneWidget);
  });
}
