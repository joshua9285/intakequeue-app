import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/core/widgets/page_parts.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/features/staff/outage/outage_screen.dart';
import 'package:intakequeue_app/features/staff/widgets/staff_columns.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<void> _pump(WidgetTester tester, SampleDeskSource source) async {
  tester.view.physicalSize = const Size(1400, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(staffSession(StaffRole.desk)),
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: OutageScreen(source: source)),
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

Future<void> _recordOutage(WidgetTester tester, {String start = '09:00', String end = '10:30'}) async {
  await tester.enterText(_field('Started (HH:MM)'), start);
  await tester.enterText(_field('Ended (HH:MM)'), end);
  await tester.enterText(_field('Reason (optional)'), 'Internet down');
  await _tap(tester, find.widgetWithText(FilledButton, 'Save outage'));
}

Future<void> _line(WidgetTester tester, {required String timeIn, String? done}) async {
  await tester.enterText(find.widgetWithText(TextField, 'Name'), 'patient 1');
  await _tap(tester, find.text('Search'));
  await _tap(tester, find.textContaining('Patient 1, Sample'));
  await _tap(tester, find.widgetWithText(DropdownMenuFormField<String>, 'Service'));
  await _tap(tester, find.text('Dental').last);
  await tester.enterText(_field('Paper no.'), 'P-002');
  await tester.enterText(_field('Time in (HH:MM)'), timeIn);
  if (done != null) await tester.enterText(_field('Time done (HH:MM, optional)'), done);
  await _tap(tester, find.widgetWithText(FilledButton, 'Save line'));
}

void main() {
  testWidgets('paper columns are shown', (tester) async {
    await _pump(tester, SampleDeskSource());
    for (final c in ['Paper no.', 'Name', 'Service', 'Time in', 'Time done']) {
      expect(find.text(c), findsWidgets, reason: c);
    }
    expect(
      find.text('Only time in and time done are saved. A line without time done is saved as Incomplete.'),
      findsOneWidget,
    );
  });

  testWidgets('record an outage, then encode a line; it appears with its status', (tester) async {
    await _pump(tester, SampleDeskSource());
    await _recordOutage(tester);
    expect(find.text('Type in the paper log'), findsOneWidget);
    await _line(tester, timeIn: '09:05', done: '09:40');
    final row = find.ancestor(of: find.text('P-002'), matching: find.byKey(const ValueKey('line'))).first;
    expect(find.descendant(of: row, matching: find.text('Sample Patient 1')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('Completed')), findsOneWidget);
  });

  testWidgets('time done before time in is refused', (tester) async {
    await _pump(tester, SampleDeskSource());
    await _recordOutage(tester);
    await _line(tester, timeIn: '09:40', done: '09:05');
    expect(find.text('Time done must be after time in'), findsOneWidget);
    expect(find.byKey(const ValueKey('line')), findsNothing);
  });

  testWidgets('outage end before start is refused', (tester) async {
    await _pump(tester, SampleDeskSource());
    await _recordOutage(tester, start: '10:30', end: '09:00');
    expect(find.text('The end must be after the start'), findsOneWidget);
    // Only the empty place on the right says the name; the type-in card itself stays closed.
    expect(find.widgetWithText(SectionCard, 'Type in the paper log'), findsNothing);
    expect(find.widgetWithText(StaffWaiting, 'Type in the paper log'), findsOneWidget);
  });

  testWidgets('a line without time done shows Incomplete', (tester) async {
    await _pump(tester, SampleDeskSource());
    await _recordOutage(tester);
    await _line(tester, timeIn: '09:05');
    final row = find.ancestor(of: find.text('P-002'), matching: find.byKey(const ValueKey('line'))).first;
    expect(find.descendant(of: row, matching: find.text('Incomplete')), findsOneWidget);
  });

  testWidgets('a second line for the same patient on the same day is refused in plain words', (tester) async {
    await _pump(tester, SampleDeskSource());
    await _recordOutage(tester);
    await _line(tester, timeIn: '09:05', done: '09:40');
    await _line(tester, timeIn: '09:50');
    expect(find.textContaining('This patient already has a visit on that day.'), findsOneWidget);
    expect(find.byKey(const ValueKey('line')), findsOneWidget);
  });

  testWidgets('an earlier outage opens with its lines', (tester) async {
    await _pump(tester, SampleDeskSource());
    await _tap(tester, find.textContaining('Internet down').first);
    expect(find.text('Sample Patient 4'), findsOneWidget);
  });
}
