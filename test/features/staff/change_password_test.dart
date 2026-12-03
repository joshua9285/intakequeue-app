import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/own_password_source.dart';
import 'package:intakequeue_app/features/staff/auth/change_password_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// After the password changes, the database clears the flag; reloading gives the same staff without it.
class _FirstLogin extends FakeSession {
  _FirstLogin(StaffRole role) : super(staffSession(role, mustChangePassword: true));

  @override
  Future<void> refresh() async => snapshot = staffSession(snapshot.role!);
}

Future<void> _open(WidgetTester tester, FakeSession session, OwnPasswordSource source) async {
  tester.view.physicalSize = const Size(1280, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: Routes.staffChangePassword,
    routes: [
      GoRoute(
        path: Routes.staffChangePassword,
        builder: (_, _) => Scaffold(body: ChangePasswordScreen(source: source)),
      ),
      for (final r in [Routes.staff, Routes.desk, Routes.admin])
        GoRoute(
          path: r,
          builder: (_, _) => Scaffold(body: Text('Home $r')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    SessionScope(
      session: session,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String password, String again) async {
  await tester.enterText(find.byKey(const Key('new-password')), password);
  await tester.enterText(find.byKey(const Key('confirm-password')), again);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the rules live while typing', (tester) async {
    await _open(tester, _FirstLogin(StaffRole.healthWorker), SampleOwnPasswordSource());
    expect(find.text('Set your password'), findsOneWidget);
    expect(find.textContaining('account has a temporary password'), findsOneWidget);
    await _type(tester, 'sunrise', '');
    expect(find.text('At least 8 characters'), findsOneWidget);
    await _type(tester, 'sunrise42', '');
    expect(find.text('At least 8 characters (done)'), findsOneWidget);
    expect(find.text('A letter and a number (done)'), findsOneWidget);
  });

  testWidgets('a weak password or two different ones is not saved', (tester) async {
    final source = SampleOwnPasswordSource();
    await _open(tester, _FirstLogin(StaffRole.healthWorker), source);
    await _type(tester, 'password123', 'password123');
    await _tap(tester, find.text('Save and continue'));
    expect(source.saved, isNull);
    expect(find.text('Set your password'), findsOneWidget);

    await _type(tester, 'sunrise42', 'sunrise24');
    await _tap(tester, find.text('Save and continue'));
    expect(find.text('The two passwords are not the same'), findsOneWidget);
    expect(source.saved, isNull);
  });

  testWidgets('the email name is not allowed in the password', (tester) async {
    final source = SampleOwnPasswordSource(email: 'maria.nurse@example.com');
    await _open(tester, _FirstLogin(StaffRole.healthWorker), source);
    await _type(tester, 'maria.nurse7', 'maria.nurse7');
    await _tap(tester, find.text('Save and continue'));
    expect(find.text('Does not contain your email name'), findsOneWidget);
    expect(source.saved, isNull);
  });

  testWidgets('a good password is saved and the health worker goes to their station', (tester) async {
    final source = SampleOwnPasswordSource();
    final session = _FirstLogin(StaffRole.healthWorker);
    await _open(tester, session, source);
    await _type(tester, 'sunrise42', 'sunrise42');
    await _tap(tester, find.text('Save and continue'));
    expect(source.saved, 'sunrise42');
    expect(session.snapshot.mustChangePassword, isFalse);
    expect(find.text('Home ${Routes.staff}'), findsOneWidget);
    expect(find.text('Password saved. Use it from now on.'), findsOneWidget);
  });

  testWidgets('front desk staff go to the front desk after saving', (tester) async {
    await _open(tester, _FirstLogin(StaffRole.desk), SampleOwnPasswordSource());
    await _type(tester, 'sunrise42', 'sunrise42');
    await _tap(tester, find.text('Save and continue'));
    expect(find.text('Home ${Routes.desk}'), findsOneWidget);
  });

  testWidgets('a refusal from the server is shown and nothing moves', (tester) async {
    final source = SampleOwnPasswordSource(failWith: 'Choose a password different from the temporary one.');
    await _open(tester, _FirstLogin(StaffRole.healthWorker), source);
    await _type(tester, 'sunrise42', 'sunrise42');
    await _tap(tester, find.text('Save and continue'));
    expect(find.text('Choose a password different from the temporary one.'), findsOneWidget);
    expect(find.text('Set your password'), findsOneWidget);
  });

  testWidgets('log out asks first, then logs out', (tester) async {
    final session = _FirstLogin(StaffRole.healthWorker);
    await _open(tester, session, SampleOwnPasswordSource());
    await _tap(tester, find.widgetWithText(TextButton, 'Log out'));
    expect(find.text('Log out?'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('confirm-log-out')));
    expect(session.snapshot.isLoggedIn, isFalse);
  });
}
