import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/role_guard.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';

import '../helpers/fake_session.dart';

String? go(String location, SessionSnapshot s) => guardRedirect(Uri.parse(location), s);

void main() {
  const guest = SessionSnapshot.guest();
  const patient = SessionSnapshot.patient();
  final admin = staffSession(StaffRole.admin);
  final desk = staffSession(StaffRole.desk);
  final nurse = staffSession(StaffRole.healthWorker);

  group('public pages', () {
    test('everyone can open the landing page and the public display', () {
      for (final s in [guest, patient, admin, desk, nurse]) {
        expect(go(Routes.landing, s), isNull);
        expect(go(Routes.display, s), isNull);
        expect(go(Routes.help, s), isNull, reason: 'help is public for everyone');
        expect(go(Routes.displayFor('VITALS'), s), isNull);
      }
    });
    test('unknown paths are left to the "Page not found" screen', () {
      expect(go('/nothing-here', guest), isNull);
    });
    test('nothing is decided while the saved login is still loading', () {
      expect(go(Routes.admin, const SessionSnapshot.loading()), isNull);
    });
  });

  group('guests', () {
    test('patient pages send guests to log in and remember where they were going', () {
      expect(go(Routes.patientBook, guest), '/login?from=%2Fpatient%2Fbook');
    });
    test('staff pages send guests to the staff log in', () {
      expect(go(Routes.desk, guest), '/staff/login?from=%2Fstaff%2Fdesk');
      expect(go(Routes.admin, guest), startsWith(Routes.staffLogin));
      expect(go(Routes.reports, guest), startsWith(Routes.staffLogin));
    });
    test('guests can open the log in and sign-up pages', () {
      expect(go(Routes.login, guest), isNull);
      expect(go(Routes.register, guest), isNull);
      expect(go(Routes.staffLogin, guest), isNull);
    });
  });

  group('after logging in', () {
    test('each kind of user lands on their own home', () {
      expect(go(Routes.login, patient), Routes.patient);
      expect(go(Routes.staffLogin, admin), Routes.admin);
      expect(go(Routes.staffLogin, desk), Routes.desk);
      expect(go(Routes.staffLogin, nurse), Routes.staff);
    });
    test('returns to the page asked for before logging in, when allowed', () {
      expect(go('/login?from=%2Fpatient%2Fbook', patient), Routes.patientBook);
      expect(go('/staff/login?from=%2Fadmin%2Fsettings', admin), Routes.adminSettings);
    });
    test('ignores a "from" page the user may not open', () {
      expect(go('/staff/login?from=%2Fadmin', desk), Routes.desk);
    });
    test('ignores "from" links to other websites', () {
      expect(go('/login?from=https%3A%2F%2Fevil.example', patient), Routes.patient);
      expect(go('/login?from=%2F%2Fevil.example', patient), Routes.patient);
    });
  });

  group('patients', () {
    test('open every patient page', () {
      for (final r in [
        Routes.patient,
        Routes.patientBook,
        Routes.patientQueue,
        Routes.patientFamily,
        Routes.patientPrivacy,
      ]) {
        expect(go(r, patient), isNull, reason: r);
      }
    });
    test('cannot open staff, reports or admin pages', () {
      expect(go(Routes.desk, patient), Routes.forbidden);
      expect(go(Routes.station('VITALS'), patient), Routes.forbidden);
      expect(go(Routes.reports, patient), Routes.forbidden);
      expect(go(Routes.admin, patient), Routes.forbidden);
    });
  });

  group('staff roles', () {
    test('staff opening a patient page go to their own home', () {
      expect(go(Routes.patient, desk), Routes.desk);
    });
    test('admin opens everything on the staff side', () {
      for (final r in [
        Routes.staff,
        Routes.desk,
        Routes.station('ASSESS'),
        Routes.reports,
        Routes.reportsPrediction,
        Routes.reportsDiagnoses,
        Routes.reportsPrivacy,
        Routes.adminAuditLog,
      ]) {
        expect(go(r, admin), isNull, reason: r);
      }
    });
    test('front desk: desk, stations, exceptions and dashboard; not admin or prediction', () {
      expect(go(Routes.deskCheckIn, desk), isNull);
      expect(go(Routes.station('ASSESS'), desk), isNull);
      expect(go(Routes.exceptions, desk), isNull);
      expect(go(Routes.reports, desk), isNull);
      expect(go(Routes.reportsPrediction, desk), Routes.forbidden);
      expect(go(Routes.reportsDiagnoses, desk), Routes.forbidden);
      expect(go(Routes.reportsPrivacy, desk), Routes.forbidden);
      expect(go(Routes.adminSettings, desk), Routes.forbidden);
    });
    test('health worker: stations, reports and prediction; not the desk or admin', () {
      expect(go(Routes.station('CONSULT'), nurse), isNull);
      expect(go(Routes.stationVisit('CONSULT', '101'), nurse), isNull);
      expect(go(Routes.reportsPrediction, nurse), isNull);
      expect(go(Routes.reportsDiagnoses, nurse), isNull);
      expect(go(Routes.reportsPrivacy, nurse), Routes.forbidden);
      expect(go(Routes.deskWalkIn, nurse), Routes.forbidden);
      expect(go(Routes.admin, nurse), Routes.forbidden);
    });
    test('outage log: desk and admin only (they type in the paper log)', () {
      expect(go(Routes.outage, nurse), Routes.forbidden);
      expect(go(Routes.outage, desk), isNull);
      expect(go(Routes.outage, admin), isNull);
    });
    test('staff who must change their password go there first', () {
      final fresh = staffSession(StaffRole.desk, mustChangePassword: true);
      expect(go(Routes.desk, fresh), Routes.staffChangePassword);
      expect(go(Routes.staffChangePassword, fresh), isNull);
      expect(go(Routes.landing, fresh), isNull);
    });
    test('a deactivated account sees only public pages', () {
      final off = SessionSnapshot.inactiveStaff(staffProfile(StaffRole.desk, active: false));
      expect(go(Routes.desk, off), Routes.accountDisabled);
      expect(go(Routes.staffLogin, off), Routes.accountDisabled);
      expect(go(Routes.accountDisabled, off), isNull);
      expect(go(Routes.display, off), isNull);
    });
  });

  group('access table', () {
    test('the longest matching prefix wins', () {
      expect(ruleFor(Routes.staffLogin)!.access, Access.guestOnly);
      expect(ruleFor(Routes.staff)!.access, Access.staff);
      expect(ruleFor(Routes.reportsPrediction)!.roles, {StaffRole.admin, StaffRole.healthWorker});
      expect(ruleFor(Routes.reportsDiagnoses)!.roles, {StaffRole.admin, StaffRole.healthWorker});
      expect(ruleFor(Routes.reportsPrivacy)!.roles, {StaffRole.admin});
      expect(ruleFor('/patients'), isNull, reason: 'a prefix must end at a slash');
    });
  });
}
