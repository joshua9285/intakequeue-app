import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/models/station_queue.dart';
import 'package:intakequeue_app/data/repositories/sample_desk_source.dart';
import 'package:intakequeue_app/features/staff/desk/close_day_screen.dart';
import 'package:intakequeue_app/features/staff/widgets/door_panel.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Another desk started serving someone a moment before.
class _JustStarted extends SampleDeskSource {
  @override
  Future<int> closeDay() async => throw const QueueActionException('A patient is still being served');
}

Future<void> _pump(WidgetTester tester, SampleDeskSource source) async {
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    SessionScope(
      session: FakeSession(staffSession(StaffRole.desk)),
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: CloseDayScreen(source: source)),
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

Finder _count(String group) =>
    find.descendant(of: find.byKey(ValueKey('group-$group')), matching: find.byKey(const ValueKey('count')));

String _countText(WidgetTester tester, String group) => tester.widget<Text>(_count(group)).data!;

Finder _close() => find.widgetWithText(FilledButton, 'Close the day');

void main() {
  testWidgets('preview counts each group', (tester) async {
    final source = SampleDeskSource()..addEmergency(6, 'S01');
    await _pump(tester, source);
    expect(_countText(tester, 'noshow'), '2');
    expect(_countText(tester, 'reschedule'), '1');
    expect(_countText(tester, 'incomplete'), '1');
    expect(_countText(tester, 'emergency'), '1');
  });

  testWidgets('reschedule bookings are kept, not no-shows', (tester) async {
    await _pump(tester, SampleDeskSource());
    await _tap(tester, find.text('Kept: Please reschedule'));
    expect(
      find.descendant(of: find.byKey(const ValueKey('group-reschedule')), matching: find.textContaining('IQ-000104')),
      findsOneWidget,
    );
    await _tap(tester, find.text('Will become No-show'));
    expect(
      find.descendant(of: find.byKey(const ValueKey('group-noshow')), matching: find.textContaining('IQ-000104')),
      findsNothing,
    );
  });

  testWidgets('blocked while someone is in service', (tester) async {
    final source = SampleDeskSource()..serveNow('F-001');
    await _pump(tester, source);
    expect(find.text('Still being served: F-001. Finish them first.'), findsOneWidget);
    expect(tester.widget<FilledButton>(_close()).onPressed, isNull);
  });

  testWidgets('confirm closes and shows the counts', (tester) async {
    final source = SampleDeskSource();
    await _pump(tester, source);
    await _tap(tester, _close());
    expect(
      find.text(
        '2 bookings become No-show and 1 visit becomes Incomplete. This cannot be undone, so check the lists first.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Corrections'), findsNothing);
    await _tap(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Close the day')));
    final door = find.byType(DoorPanel);
    expect(find.descendant(of: door, matching: find.text('Day closed')), findsOneWidget);
    expect(find.descendant(of: door, matching: find.text('1 visit marked Incomplete')), findsOneWidget);
    expect(find.descendant(of: door, matching: find.text('2 bookings marked No-show')), findsOneWidget);
    final today = await source.todaysBookings();
    expect(today.where((b) => b.status == 'no_show'), hasLength(3));
  });

  testWidgets('a refusal is shown and the list reloads', (tester) async {
    await _pump(tester, _JustStarted());
    await _tap(tester, _close());
    await _tap(tester, find.descendant(of: find.byType(AlertDialog), matching: find.text('Close the day')));
    expect(find.text('A patient is still being served'), findsOneWidget);
    expect(find.byType(DoorPanel), findsNothing);
  });

  test('the confirm note counts what changes and says it is final', () {
    expect(closeNote(1, 0), '1 booking becomes No-show. This cannot be undone, so check the lists first.');
    expect(closeNote(0, 3), '3 visits become Incomplete. This cannot be undone, so check the lists first.');
    expect(closeNote(0, 0), 'No booking or visit changes. This cannot be undone, so check the lists first.');
  });
}
