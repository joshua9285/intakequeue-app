import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/core/utils/reset_throttle.dart';
import 'package:intakequeue_app/data/repositories/password_reset_source.dart';
import 'package:intakequeue_app/data/repositories/sample_password_reset_source.dart';
import 'package:intakequeue_app/features/patient/auth/forgot_password_screen.dart';
import 'package:intakequeue_app/features/patient/auth/reset_password_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_session.dart';

Future<FakeSession> open(
  WidgetTester t,
  SamplePasswordResetSource source,
  String location, {
  SessionSnapshot snapshot = const SessionSnapshot.guest(),
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(1200, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final session = FakeSession(snapshot);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: Routes.forgotPassword,
        builder: (_, _) => ForgotPasswordScreen(source: source),
      ),
      GoRoute(
        path: Routes.resetPassword,
        builder: (_, _) => ResetPasswordScreen(source: source),
      ),
      GoRoute(
        path: Routes.login,
        builder: (_, _) => const Scaffold(body: Text('LOGIN PAGE')),
      ),
    ],
  );
  await t.pumpWidget(
    SessionScope(
      session: session,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await t.pumpAndSettle();
  return session;
}

void main() {
  group('forgot password', () {
    testWidgets('checks the email before asking', (t) async {
      final source = SamplePasswordResetSource();
      await open(t, source, Routes.forgotPassword);
      await t.tap(find.text('Send reset link'));
      await t.pumpAndSettle();
      expect(find.text('Email is required'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), 'not an email');
      await t.tap(find.text('Send reset link'));
      await t.pumpAndSettle();
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(source.requestedFor, isEmpty);
    });

    testWidgets('gives the same answer with the address hidden, then makes the person wait', (t) async {
      final source = SamplePasswordResetSource();
      await open(t, source, Routes.forgotPassword);
      await t.enterText(find.byType(TextFormField), '  maria@example.com ');
      await t.tap(find.text('Send reset link'));
      await t.pumpAndSettle();
      expect(source.requestedFor, ['maria@example.com']);
      expect(find.textContaining('If an account exists for ma'), findsOneWidget);
      final shown = t.widget<Text>(find.textContaining('If an account exists')).data!;
      expect(shown, isNot(contains('maria@'))); // the full name is never shown back
      expect(find.textContaining('Send again in'), findsOneWidget);
      // The button is disabled while waiting.
      await t.tap(find.textContaining('Send again in'), warnIfMissed: false);
      await t.pump();
      expect(source.requestedFor, hasLength(1));
      await t.pump(const Duration(seconds: 61));
    });

    testWidgets('does not reveal anything when the server is too busy or unreachable', (t) async {
      final source = SamplePasswordResetSource(result: ResetLinkResult.rateLimited);
      await open(t, source, Routes.forgotPassword);
      await t.enterText(find.byType(TextFormField), 'maria@example.com');
      await t.tap(find.text('Send reset link'));
      await t.pumpAndSettle(const Duration(seconds: 1));
      expect(find.textContaining('Too many requests'), findsOneWidget);
      expect(find.textContaining('If an account exists'), findsNothing);
      await t.pump(const Duration(seconds: 61));
    });

    testWidgets('an offline answer does not use up the limit', (t) async {
      final source = SamplePasswordResetSource(result: ResetLinkResult.offline);
      await open(t, source, Routes.forgotPassword);
      await t.enterText(find.byType(TextFormField), 'maria@example.com');
      await t.tap(find.text('Send reset link'));
      await t.pumpAndSettle();
      expect(find.textContaining('Could not reach the server'), findsOneWidget);
      expect(await ResetThrottle().waitTime(), isNull);
    });

    testWidgets('has a way back to log in', (t) async {
      await open(t, SamplePasswordResetSource(), Routes.forgotPassword);
      await t.tap(find.text('Back to log in'));
      await t.pumpAndSettle();
      expect(find.text('LOGIN PAGE'), findsOneWidget);
    });

    test('masks the address', () {
      expect(ForgotPasswordScreen.mask('maria@example.com'), startsWith('ma'));
      expect(ForgotPasswordScreen.mask('maria@example.com'), endsWith('@example.com'));
      expect(ForgotPasswordScreen.mask('a@example.com'), isNot('a@example.com'));
    });
  });

  group('reset password', () {
    testWidgets('will not save a weak or mismatched password', (t) async {
      final source = SamplePasswordResetSource();
      await open(t, source, Routes.resetPassword, snapshot: const SessionSnapshot.recovering());
      await t.enterText(find.byType(TextField).at(0), 'password123');
      await t.enterText(find.byType(TextField).at(1), 'password124');
      await t.pump();
      expect(find.text('The two passwords are not the same'), findsOneWidget);
      await t.tap(find.text('Change password'));
      await t.pumpAndSettle();
      expect(source.newPasswords, isEmpty);
    });

    testWidgets('changes a strong password, signs out and goes to log in', (t) async {
      final source = SamplePasswordResetSource();
      final session = await open(t, source, Routes.resetPassword, snapshot: const SessionSnapshot.recovering());
      await t.enterText(find.byType(TextField).at(0), 'blue-river-42');
      await t.enterText(find.byType(TextField).at(1), 'blue-river-42');
      await t.tap(find.text('Change password'));
      await t.pumpAndSettle();
      expect(source.newPasswords, ['blue-river-42']);
      expect(session.snapshot.kind, UserKind.guest);
      expect(find.text('LOGIN PAGE'), findsOneWidget);
      expect(find.textContaining('Password changed'), findsOneWidget);
    });

    testWidgets('shows the server message and stays on the page when it refuses', (t) async {
      final source = SamplePasswordResetSource(changeError: 'This reset link has expired or was already used.');
      await open(t, source, Routes.resetPassword, snapshot: const SessionSnapshot.recovering());
      await t.enterText(find.byType(TextField).at(0), 'blue-river-42');
      await t.enterText(find.byType(TextField).at(1), 'blue-river-42');
      await t.tap(find.text('Change password'));
      await t.pumpAndSettle();
      expect(find.textContaining('expired or was already used'), findsOneWidget);
      expect(find.text('Choose a new password'), findsWidgets);
    });

    testWidgets('cancel signs out', (t) async {
      final session = await open(
        t,
        SamplePasswordResetSource(),
        Routes.resetPassword,
        snapshot: const SessionSnapshot.recovering(),
      );
      await t.tap(find.text('Cancel and log in later'));
      await t.pumpAndSettle();
      expect(session.snapshot.kind, UserKind.guest);
      expect(find.text('LOGIN PAGE'), findsOneWidget);
    });
  });
}
