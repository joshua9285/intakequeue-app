import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/role_guard.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';

String? go(String location, SessionSnapshot s) => guardRedirect(Uri.parse(location), s);

void main() {
  const recovering = SessionSnapshot.recovering();

  group('while a password reset link is in use', () {
    test('every page except the reset page sends the person back to it', () {
      for (final path in [
        Routes.landing,
        Routes.login,
        Routes.patient,
        Routes.admin,
        Routes.desk,
        Routes.forgotPassword,
      ]) {
        expect(go(path, recovering), Routes.resetPassword, reason: path);
      }
    });
    test('the reset page and the public display stay open', () {
      expect(go(Routes.resetPassword, recovering), isNull);
      expect(go(Routes.display, recovering), isNull);
    });
    test('the person is not treated as logged in, and home is the reset page', () {
      expect(recovering.isLoggedIn, isFalse); // only the reset page is usable
      expect(homeFor(recovering), Routes.resetPassword);
    });
  });

  group('the reset page without a reset link', () {
    test('guests are sent to ask for a link', () {
      expect(go(Routes.resetPassword, const SessionSnapshot.guest()), Routes.forgotPassword);
    });
    test('logged-in users are sent home', () {
      expect(go(Routes.resetPassword, const SessionSnapshot.patient()), Routes.patient);
    });
    test('canOpen agrees', () {
      expect(canOpen(Routes.resetPassword, recovering), isTrue);
      expect(canOpen(Routes.resetPassword, const SessionSnapshot.guest()), isFalse);
    });
  });
}
