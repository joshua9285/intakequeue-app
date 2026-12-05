import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/core/widgets/idle_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_session.dart';

import 'package:intakequeue_app/data/models/staff_role.dart';

void main() {
  var clock = DateTime(2026, 12, 3, 9);

  Future<FakeSession> open(WidgetTester t, SessionSnapshot snapshot, {Map<String, Object>? stored}) async {
    SharedPreferences.setMockInitialValues(stored ?? {});
    final session = FakeSession(snapshot);
    await t.pumpWidget(
      MaterialApp(
        home: IdleGuard(
          session: session,
          now: () => clock,
          child: const Scaffold(body: Center(child: Text('PAGE'))),
        ),
      ),
    );
    await t.pump();
    return session;
  }

  Future<void> wait(WidgetTester t, Duration d) async {
    clock = clock.add(d);
    await t.pump(const Duration(seconds: 1));
    await t.pump();
  }

  setUp(() => clock = DateTime(2026, 12, 3, 9));

  testWidgets('staff are logged out after 60 minutes, with a warning first', (t) async {
    final session = await open(t, staffSession(StaffRole.desk));
    await wait(t, const Duration(minutes: 58));
    expect(find.textContaining('logged out in'), findsNothing);
    await wait(t, const Duration(seconds: 90));
    expect(find.textContaining('logged out in'), findsOneWidget);
    expect(session.snapshot.kind, UserKind.staff);
    await wait(t, const Duration(minutes: 2));
    expect(session.snapshot.kind, UserKind.guest);
    expect(find.textContaining('after 60 minutes without use'), findsOneWidget);
  });

  testWidgets('"Stay logged in" starts the clock again', (t) async {
    final session = await open(t, staffSession(StaffRole.desk));
    await wait(t, const Duration(minutes: 59, seconds: 20));
    await t.tap(find.text('Stay logged in'));
    await wait(t, const Duration(minutes: 20));
    expect(session.snapshot.kind, UserKind.staff);
    expect(find.textContaining('logged out in'), findsNothing);
  });

  testWidgets('patients get 30 minutes', (t) async {
    final session = await open(t, const SessionSnapshot.patient());
    await wait(t, const Duration(minutes: 20));
    expect(session.snapshot.kind, UserKind.patient);
    await wait(t, const Duration(minutes: 11));
    expect(session.snapshot.kind, UserKind.guest);
  });

  testWidgets('guests and the public display are never logged out or warned', (t) async {
    final session = await open(t, const SessionSnapshot.guest());
    await wait(t, const Duration(hours: 3));
    expect(session.snapshot.kind, UserKind.guest);
    expect(find.textContaining('logged out'), findsNothing);
  });

  testWidgets('a login left open while the browser was closed ends at once', (t) async {
    final old = clock.subtract(const Duration(hours: 5)).millisecondsSinceEpoch;
    final session = await open(t, const SessionSnapshot.patient(), stored: {'last_activity_ms': old});
    await t.pump(const Duration(seconds: 1));
    expect(session.snapshot.kind, UserKind.guest);
  });

  testWidgets('touching the page counts as use', (t) async {
    final session = await open(t, staffSession(StaffRole.admin));
    await wait(t, const Duration(minutes: 10));
    await t.tapAt(const Offset(20, 20));
    await wait(t, const Duration(minutes: 10));
    expect(session.snapshot.kind, UserKind.staff);
  });
}
