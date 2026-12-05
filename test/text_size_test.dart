import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/core/i18n/language.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_session.dart';

/// Every page must still fit when the text is enlarged to 200% (WCAG 1.4.4 Resize Text) and on the narrowest
/// phone (320 wide, WCAG 1.4.10 Reflow). A failure here means words are cut off or buttons run off the screen.
void main() {
  const guest = SessionSnapshot.guest();
  final pages = <String, (SessionSnapshot, String)>{
    'landing': (guest, Routes.landing),
    'log in': (guest, Routes.login),
    'register': (guest, Routes.register),
    'forgot password': (guest, Routes.forgotPassword),
    'staff log in': (guest, Routes.staffLogin),
    'staff register': (guest, Routes.staffRegister),
    'public display': (guest, Routes.display),
    'help': (guest, Routes.help),
    'reset password': (const SessionSnapshot.recovering(), Routes.resetPassword),
    for (final p in [
      Routes.patient,
      Routes.patientBook,
      Routes.patientAppointments,
      Routes.patientQueue,
      Routes.patientFamily,
      Routes.patientProfile,
      Routes.patientVisits,
      Routes.patientPrivacy,
    ])
      'patient $p': (const SessionSnapshot.patient(), p),
    for (final p in [
      Routes.admin,
      Routes.adminStaff,
      Routes.adminServices,
      Routes.adminStations,
      Routes.adminSchedules,
      Routes.adminLists,
      Routes.adminSettings,
      Routes.adminPatients,
      Routes.adminDuplicates,
      Routes.adminDataRequests,
      Routes.adminSimulatedData,
      Routes.adminAuditLog,
      Routes.staff,
      Routes.desk,
      Routes.deskCheckIn,
      Routes.deskWalkIn,
      Routes.exceptions,
      Routes.corrections,
      Routes.reports,
      Routes.reportsMap,
      Routes.reportsPrediction,
      Routes.reportsDiagnoses,
      Routes.reportsPrivacy,
      Routes.outage,
      Routes.staffChangePassword,
    ])
      'staff $p': (staffSession(StaffRole.admin), p),
  };

  // Filipino sentences are longer than English ones, so the patient and public pages are measured in both.
  for (final language in [AppLanguage.english, AppLanguage.filipino]) {
    for (final cfg in [(const Size(320, 640), 1.0), (const Size(360, 740), 2.0), (const Size(1280, 800), 2.0)]) {
      pages.forEach((name, spec) {
        if (language == AppLanguage.filipino && name.startsWith('staff')) return; // English only
        final suffix = language == AppLanguage.filipino ? ' in Filipino' : '';
        testWidgets('$name fits at ${cfg.$1.width.toInt()} wide, text ${(cfg.$2 * 100).toInt()}%$suffix', (t) async {
          SharedPreferences.setMockInitialValues({});
          t.view.physicalSize = cfg.$1;
          t.view.devicePixelRatio = 1;
          t.platformDispatcher.textScaleFactorTestValue = cfg.$2;
          addTearDown(t.view.reset);
          addTearDown(t.platformDispatcher.clearAllTestValues);
          await t.pumpWidget(IntakeQueueApp(session: FakeSession(spec.$1), language: LanguageController(language)));
          await t.pumpAndSettle();
          GoRouter.of(t.element(find.byType(Scaffold).first)).go(spec.$2);
          await t.pumpAndSettle(const Duration(milliseconds: 100));
          expect(t.takeException(), isNull, reason: 'layout overflow or error');
        });
      });
    }
  }
}
