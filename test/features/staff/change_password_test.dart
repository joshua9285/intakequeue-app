import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/features/staff/auth/change_password_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_session.dart';

class _Session extends FakeSession {
  _Session() : super(staffSession(StaffRole.desk, mustChangePassword: true));
  int refreshed = 0;

  @override
  Future<void> refresh() async => refreshed++;
}

/// Fig. 7: a staff account the admin just created or reset must choose its own password first.
void main() {
  Future<_Session> open(WidgetTester t, Future<void> Function(String) save) async {
    t.view.physicalSize = const Size(420, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final session = _Session();
    await t.pumpWidget(
      SessionScope(
        session: session,
        child: MaterialApp(home: ChangePasswordScreen(save: save)),
      ),
    );
    await t.pumpAndSettle();
    return session;
  }

  Future<void> fill(WidgetTester t, String a, String b) async {
    await t.enterText(find.widgetWithText(TextField, 'New password'), a);
    await t.enterText(find.widgetWithText(TextField, 'Type it again'), b);
    await t.tap(find.text('Save password and continue'));
    await t.pumpAndSettle();
  }

  testWidgets('a weak or mismatched password is not sent', (t) async {
    final sent = <String>[];
    final session = await open(t, (p) async => sent.add(p));
    await fill(t, 'password123', 'password123');
    await fill(t, 'Luisiana-2026x', 'something-else1');
    expect(find.text('The two passwords are not the same'), findsOneWidget);
    expect(sent, isEmpty);
    expect(session.refreshed, 0);
  });

  testWidgets('a good password is saved once and the session is read again so the guard lets the person in', (t) async {
    final sent = <String>[];
    final session = await open(t, (p) async => sent.add(p));
    await fill(t, 'Luisiana-2026x', 'Luisiana-2026x');
    expect(sent, ['Luisiana-2026x']);
    expect(session.refreshed, 1);
  });

  testWidgets('a failed save says so, keeps the person on the page and does not read the session', (t) async {
    final session = await open(t, (p) async => throw Exception('offline'));
    await fill(t, 'Luisiana-2026x', 'Luisiana-2026x');
    expect(find.textContaining('Could not change the password'), findsOneWidget);
    expect(session.refreshed, 0);
  });

  testWidgets('every staff page leads here until the password is set, and the screen fits a phone', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(IntakeQueueApp(session: _Session()));
    await t.pumpAndSettle();
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.desk);
    await t.pumpAndSettle();
    expect(find.text('Set your password'), findsWidgets);
    expect(t.takeException(), isNull, reason: 'layout overflow');
  });
}
