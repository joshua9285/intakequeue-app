import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/core/i18n/filipino.dart';
import 'package:intakequeue_app/core/i18n/language.dart';
import 'package:intakequeue_app/core/utils/validators.dart';
import 'package:intakequeue_app/core/widgets/resend_confirmation.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_session.dart';

Future<void> open(
  WidgetTester t,
  SessionSnapshot who,
  String route, {
  AppLanguage language = AppLanguage.filipino,
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(1280, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(IntakeQueueApp(session: FakeSession(who), language: LanguageController(language)));
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(route);
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

/// Every piece of text on the screen.
List<String> shown(WidgetTester t) => [
  for (final w in t.widgetList(find.byType(Text))) (w as Text).data ?? w.textSpan?.toPlainText() ?? '',
];

/// Opens the display settings, from the menu when the screen is narrow.
/// Opens Display settings: the labelled button on a wide screen, the icon beside Menu on a phone.
Future<void> openSettings(WidgetTester t) async {
  final labelled = find.text('Display settings');
  final button = labelled.evaluate().isNotEmpty ? labelled.first : find.byTooltip('Display settings').first;
  await t.ensureVisible(button);
  await t.tap(button);
  await t.pumpAndSettle();
}

void main() {
  // The language is remembered in one place for text built outside widgets; every test leaves it English.
  tearDown(() => LanguageController(AppLanguage.english));

  group('the Filipino catalogue', () {
    test('has no empty text, and keeps every {name} the English text has', () {
      final names = RegExp(r'\{\w+\}');
      filipino.forEach((english, fil) {
        expect(fil.trim(), isNotEmpty, reason: english);
        expect(
          names.allMatches(fil).map((m) => m.group(0)).toSet(),
          names.allMatches(english).map((m) => m.group(0)).toSet(),
          reason: english,
        );
      });
    });

    test('long sentences are really translated, not copied', () {
      final copied = [
        for (final e in filipino.entries)
          if (e.key.length > 30 && e.key == e.value) e.key,
      ];
      expect(copied, isEmpty);
    });
  });

  group('translate', () {
    test('English stays as written, and unknown text is left alone', () {
      expect(translate('Book an appointment', language: AppLanguage.english), 'Book an appointment');
      expect(translate('Something new', language: AppLanguage.filipino), 'Something new');
    });

    test('Filipino finds the sentence, fills in names and numbers, and translates the words inside', () {
      expect(translate('Book an appointment', language: AppLanguage.filipino), 'Mag-book ng appointment');
      expect(translate('Hello, Maria', language: AppLanguage.filipino), 'Kumusta, Maria');
      expect(translate('Step 2 of 5: Review', language: AppLanguage.filipino), 'Hakbang 2 sa 5: Suriin');
      expect(
        translate('Station {number} of {total}', values: {'number': 2, 'total': 5}, language: AppLanguage.filipino),
        'Istasyon 2 sa 5',
      );
    });

    test('form messages follow the chosen language', () {
      LanguageController(AppLanguage.filipino);
      expect(Validators.email(''), 'Kailangan ang email');
      LanguageController(AppLanguage.english);
      expect(Validators.email(''), 'Email is required');
    });
  });

  group('on the screen', () {
    testWidgets('the first page, log in and Help follow the choice', (t) async {
      await open(t, const SessionSnapshot.guest(), Routes.landing);
      expect(find.text('Para sa mga pasyente'), findsOneWidget);
      expect(find.text('For patients'), findsNothing);
      await open(t, const SessionSnapshot.guest(), Routes.help);
      expect(find.text('Paano ako magbo-book ng appointment?'), findsOneWidget);
      expect(find.text('How do I book an appointment?'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('the barangay notice on the first page follows the choice', (t) async {
      await open(t, const SessionSnapshot.guest(), Routes.landing);
      await t.ensureVisible(find.text('Hanapin ang iyong barangay'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hanapin ang iyong barangay'));
      await t.pumpAndSettle();
      await t.tap(find.text('Dela Paz').last);
      await t.pumpAndSettle();
      expect(find.text('Galing sa Dela Paz? Mag-book bago bumiyahe papuntang bayan.'), findsOneWidget);
      expect(find.textContaining('Coming from'), findsNothing);
    });

    testWidgets('a lost confirmation link is asked for again in Filipino', (t) async {
      SharedPreferences.setMockInitialValues({});
      const subtitle =
          'We sent a link to juan@example.com. Open it in this browser to confirm your email and continue. '
          'On another device, log in after opening it.';
      expect(
        translate(subtitle, language: AppLanguage.filipino),
        startsWith('Nagpadala kami ng link sa juan@example.com.'),
      );
      await t.pumpWidget(
        SessionScope(
          session: FakeSession(),
          child: LanguageScope(
            controller: LanguageController(AppLanguage.filipino),
            child: const MaterialApp(
              home: Scaffold(body: ResendConfirmation(email: 'juan@example.com')),
            ),
          ),
        ),
      );
      await t.tap(find.text('Ipadala muli ang link'));
      await t.pumpAndSettle();
      expect(find.textContaining('Kung hinihintay pang makumpirma ang juan@example.com'), findsOneWidget);
      await t.tap(find.text('Ipadala muli ang link'));
      await t.pumpAndSettle();
      expect(find.text('Kapapadala lang ng link. Maghintay ng 1 minuto bago humiling muli.'), findsOneWidget);
    });

    testWidgets('English is the default', (t) async {
      await open(t, const SessionSnapshot.guest(), Routes.landing, language: AppLanguage.english);
      expect(find.text('For patients'), findsOneWidget);
    });

    testWidgets('the language choice changes the page at once, and the patient pages follow', (t) async {
      await open(t, const SessionSnapshot.guest(), Routes.landing, language: AppLanguage.english);
      // In Display settings, in view in the top bar: no menu to open first.
      await openSettings(t);
      await t.tap(find.text('Filipino'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Tapos na'));
      await t.pumpAndSettle();
      expect(find.text('Para sa mga pasyente'), findsOneWidget);
      GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.help);
      await t.pumpAndSettle();
      expect(find.text('Paano ako magbo-book ng appointment?'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('the patient pages have no English left', (t) async {
      // Words that appear only in English sentences. A leftover shows up here; names and sample data have none of them.
      final english = RegExp(r'\b(the|your|you|please|this|that|with|from|have|will)\b', caseSensitive: false);
      for (final route in [
        Routes.patient,
        Routes.patientBook,
        Routes.patientAppointments,
        Routes.patientQueue,
        Routes.patientFamily,
        Routes.patientFamilyNew,
        Routes.patientProfile,
        Routes.patientVisits,
        Routes.patientPrivacy,
        Routes.login,
        Routes.register,
        Routes.forgotPassword,
        Routes.help,
        Routes.landing,
      ]) {
        final who =
            const [Routes.login, Routes.register, Routes.forgotPassword, Routes.help, Routes.landing].contains(route)
            ? const SessionSnapshot.guest()
            : const SessionSnapshot.patient();
        await open(t, who, route);
        final left = shown(t)
            .where(english.hasMatch)
            .where((s) => !s.startsWith('Sample') && !s.contains('RHU closed'))
            .toList();
        expect(left, isEmpty, reason: route);
        expect(t.takeException(), isNull, reason: route);
      }
    });

    testWidgets('on a phone Display settings is in view beside Menu, with the language first', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(IntakeQueueApp(session: FakeSession(), language: LanguageController(AppLanguage.english)));
      await t.pumpAndSettle();
      expect(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('Display settings')), findsOneWidget);
      await openSettings(t);
      final language = t.getTopLeft(find.text('Language')).dy;
      expect(language, lessThan(t.getTopLeft(find.text('Text size')).dy), reason: 'the language comes first');
      await t.tap(find.text('Filipino'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Tapos na'));
      await t.pumpAndSettle();
      expect(find.text('Para sa mga pasyente'), findsOneWidget);
    });

    testWidgets('the staff pages stay English whatever was chosen', (t) async {
      await open(t, const SessionSnapshot.guest(), Routes.staffLogin);
      expect(find.text('Admin / Staff log in'), findsOneWidget);
      await openSettings(t);
      expect(find.text('Text size'), findsOneWidget);
      expect(find.text('Language'), findsNothing, reason: 'nothing to choose on the staff pages');
      await t.tap(find.widgetWithText(FilledButton, 'Done'));
      await t.pumpAndSettle();
      await open(t, staffSession(StaffRole.admin), Routes.desk);
      final fil = filipino.entries.where((e) => e.key != e.value).map((e) => e.value).toSet();
      expect(shown(t).where(fil.contains), isEmpty);
      await openSettings(t);
      expect(find.text('Language'), findsNothing);
    });
  });
}
