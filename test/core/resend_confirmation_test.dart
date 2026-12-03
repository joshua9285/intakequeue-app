import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/core/widgets/login_form.dart';
import 'package:intakequeue_app/core/widgets/resend_confirmation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../helpers/fake_session.dart';

/// An account whose email is not confirmed yet can ask for the link again.
class _NotConfirmed extends FakeSession {
  Object? refusal;

  @override
  Future<void> signIn({required String identifier, required String password}) async =>
      throw const AuthException('Email not confirmed', code: 'email_not_confirmed');

  @override
  Future<void> resendConfirmation(String email) async {
    if (refusal != null) throw refusal!;
    await super.resendConfirmation(email);
  }
}

Future<void> _pump(WidgetTester t, FakeSession session, Widget child) async {
  SharedPreferences.setMockInitialValues({});
  await t.pumpWidget(
    SessionScope(
      session: session,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> _logIn(WidgetTester t, String login) async {
  await t.enterText(find.byKey(const Key('login-email')), login);
  await t.enterText(find.byKey(const Key('login-password')), 'secret-pass1');
  await _press(t, 'Log in');
}

Future<void> _press(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label));
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('log in refused as not confirmed: the link is sent to that email', (t) async {
    final session = _NotConfirmed();
    await _pump(t, session, const LoginForm(submitLabel: 'Log in'));
    expect(find.text('Send the link again'), findsNothing);
    await _logIn(t, 'juan@example.com');
    expect(find.textContaining('Confirm your email first'), findsOneWidget);
    expect(find.byKey(const Key('resend-email')), findsNothing);
    await _press(t, 'Send the link again');
    expect(session.resent, ['juan@example.com']);
    expect(find.textContaining('a new link is on its way'), findsOneWidget);
  });

  testWidgets('with a username the person types the email, because the app never learns it', (t) async {
    final session = _NotConfirmed();
    await _pump(t, session, const LoginForm(submitLabel: 'Log in'));
    await _logIn(t, 'juan.sample');
    await _press(t, 'Send the link again');
    expect(session.resent, isEmpty);
    expect(find.text('Email is required'), findsOneWidget);
    await t.enterText(find.byKey(const Key('resend-email')), ' juan@example.com ');
    await _press(t, 'Send the link again');
    expect(session.resent, ['juan@example.com']);
  });

  testWidgets('a second try within a minute is not sent', (t) async {
    final session = FakeSession();
    await _pump(t, session, const ResendConfirmation(email: 'juan@example.com'));
    await _press(t, 'Send the link again');
    await _press(t, 'Send the link again');
    expect(session.resent, hasLength(1));
    expect(find.text('A link was just sent. Wait 1 minute before asking again.'), findsOneWidget);
  });

  testWidgets('fits a small phone at 200 percent text', (t) async {
    t.view
      ..physicalSize = const Size(320, 700)
      ..devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await _pump(t, FakeSession(), const ResendConfirmation());
    await t.enterText(find.byKey(const Key('resend-email')), 'a.rather.long.address@example.com');
    await _press(t, 'Send the link again');
    expect(find.textContaining('a new link is on its way'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets("the server's own limit is said in plain words", (t) async {
    final session = _NotConfirmed()..refusal = const AuthException('x', code: 'over_email_send_rate_limit');
    await _pump(t, session, const ResendConfirmation(email: 'juan@example.com'));
    await _press(t, 'Send the link again');
    expect(find.text('A link was just sent. Wait a minute before asking again.'), findsOneWidget);
  });
}
