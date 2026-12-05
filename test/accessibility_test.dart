import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_session.dart';

/// WCAG contrast ratio between two colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('theme colours meet WCAG AA (4.5:1 for text)', () {
    for (final entry in {'light': AppTheme.light, 'dark': AppTheme.dark}.entries) {
      test('${entry.key} theme', () {
        final c = entry.value.colorScheme;
        final pairs = {
          'text on page': [c.onSurface, c.surface],
          'quiet text on page': [c.onSurfaceVariant, c.surface],
          'button text': [c.onPrimary, c.primary],
          'link text on page (buttons and links use secondary)': [c.secondary, c.surface],
          'error text': [c.error, c.surface],
          'text on error box': [c.onErrorContainer, c.errorContainer],
          'text on tinted box': [c.onSecondaryContainer, c.secondaryContainer],
          'notice (inverse)': [c.onInverseSurface, c.inverseSurface],
          'notice button': [c.inversePrimary, c.inverseSurface],
        };
        final failing = [
          for (final e in pairs.entries)
            if (contrast(e.value[0], e.value[1]) < 4.5)
              '${e.key} (${contrast(e.value[0], e.value[1]).toStringAsFixed(2)})',
        ];
        expect(failing, isEmpty, reason: '${entry.key} theme');
      });
    }
  });

  // The pages people use, opened on a small phone and on a desktop: no overflow, big enough taps,
  // readable contrast, and every tappable thing has a name for screen readers.
  final pages = <String, (SessionSnapshot, String)>{
    'landing': (const SessionSnapshot.guest(), Routes.landing),
    'patient log in': (const SessionSnapshot.guest(), Routes.login),
    'register': (const SessionSnapshot.guest(), Routes.register),
    'forgot password': (const SessionSnapshot.guest(), Routes.forgotPassword),
    'staff log in': (const SessionSnapshot.guest(), Routes.staffLogin),
    'public display': (const SessionSnapshot.guest(), Routes.display),
    'help': (const SessionSnapshot.guest(), Routes.help),
    'reset password': (const SessionSnapshot.recovering(), Routes.resetPassword),
    'patient home': (const SessionSnapshot.patient(), Routes.patient),
    'book': (const SessionSnapshot.patient(), Routes.patientBook),
    'my appointments': (const SessionSnapshot.patient(), Routes.patientAppointments),
    'my queue': (const SessionSnapshot.patient(), Routes.patientQueue),
    'family': (const SessionSnapshot.patient(), Routes.patientFamily),
    'account': (const SessionSnapshot.patient(), Routes.patientProfile),
    'past visits': (const SessionSnapshot.patient(), Routes.patientVisits),
    'privacy requests': (const SessionSnapshot.patient(), Routes.patientPrivacy),
  };

  for (final size in const [Size(360, 740), Size(1280, 800)]) {
    pages.forEach((name, spec) {
      testWidgets('$name at ${size.width.toInt()} wide', (t) async {
        SharedPreferences.setMockInitialValues({});
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final handle = t.ensureSemantics();
        await t.pumpWidget(IntakeQueueApp(session: FakeSession(spec.$1)));
        await t.pumpAndSettle();
        GoRouter.of(t.element(find.byType(Scaffold).first)).go(spec.$2);
        await t.pumpAndSettle(const Duration(milliseconds: 100));

        expect(t.takeException(), isNull, reason: 'layout overflow or error');
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        await expectLater(t, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    });
  }

  for (final path in [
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
  ]) {
    testWidgets('staff page $path fits a phone', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final handle = t.ensureSemantics();
      await t.pumpWidget(IntakeQueueApp(session: FakeSession(staffSession(StaffRole.admin))));
      await t.pumpAndSettle();
      GoRouter.of(t.element(find.byType(Scaffold).first)).go(path);
      await t.pumpAndSettle(const Duration(milliseconds: 100));
      expect(t.takeException(), isNull, reason: 'layout overflow or error');
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }
}
