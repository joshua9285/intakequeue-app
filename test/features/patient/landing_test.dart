import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/core/i18n/language.dart';
import 'package:intakequeue_app/features/patient/landing/landing_reveal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_session.dart';

const phone = Size(360, 740);
final backToTop = find.byType(FloatingActionButton);

Future<void> open(
  WidgetTester t, {
  Size size = phone,
  bool still = false,
  AppLanguage language = AppLanguage.english,
}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  if (still) {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  await t.pumpWidget(IntakeQueueApp(session: FakeSession(), language: LanguageController(language)));
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.landing);
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

ScrollPosition page(WidgetTester t) => Scrollable.of(t.element(find.byType(LandingReveal).first)).position;

/// How visible each section is, top to bottom: 0 hidden, 1 shown.
List<double> sections(WidgetTester t) => [
  for (final e in find.byType(LandingReveal).evaluate())
    t.widget<Opacity>(find.descendant(of: find.byWidget(e.widget), matching: find.byType(Opacity)).first).opacity,
];

void main() {
  tearDown(() => LanguageController(AppLanguage.english));

  group('back to top', () {
    testWidgets('shows only after scrolling, and returns to the top', (t) async {
      await open(t);
      expect(backToTop, findsNothing);
      page(t).jumpTo(1200);
      await t.pumpAndSettle();
      await t.tap(backToTop);
      await t.pumpAndSettle();
      expect(page(t).pixels, 0);
      expect(backToTop, findsNothing);
    });

    testWidgets('goes at once for people who asked for less motion', (t) async {
      await open(t, still: true);
      page(t).jumpTo(1200);
      await t.pumpAndSettle();
      await t.tap(backToTop);
      await t.pump();
      expect(page(t).pixels, 0);
    });

    testWidgets('the keyboard starts again from the top, not from the middle of the page', (t) async {
      await open(t);
      // Far down the page first, so there is something for the focus to fall back to.
      page(t).jumpTo(page(t).maxScrollExtent);
      await t.pumpAndSettle();
      // The help link in the questions is far down the page.
      Focus.of(t.element(find.text('More help: booking, queue numbers, privacy'))).requestFocus();
      await t.pumpAndSettle();
      Focus.of(t.element(find.byIcon(Icons.arrow_upward))).requestFocus();
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(page(t).pixels, 0);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      expect(page(t).pixels, 0);
      expect(t.getRect(find.byWidget(primaryFocus!.context!.widget)).top, lessThan(phone.height));
    });

    testWidgets('has a Filipino name, and is big enough to tap', (t) async {
      final handle = t.ensureSemantics();
      await open(t, language: AppLanguage.filipino);
      page(t).jumpTo(1200);
      await t.pumpAndSettle();
      expect(find.byTooltip('Bumalik sa itaas'), findsOneWidget);
      expect(t.getSize(backToTop).shortestSide, greaterThanOrEqualTo(48));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    for (final size in const [phone, Size(1280, 800)]) {
      testWidgets('does not cover the footer at ${size.width.toInt()} wide', (t) async {
        await open(t, size: size);
        page(t).jumpTo(page(t).maxScrollExtent);
        await t.pumpAndSettle();
        final law = t.getRect(find.textContaining('RA 10173').last);
        expect(t.getRect(backToTop).overlaps(law), isFalse);
      });
    }
  });

  group('sections', () {
    testWidgets('are hidden below the screen, appear when scrolled to, and stay', (t) async {
      await open(t);
      expect(sections(t), [0, 0, 0, 0]);
      final first = t.getTopLeft(find.byType(LandingReveal).first).dy;
      page(t).jumpTo(first - phone.height + 100);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(sections(t).first, inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(sections(t), [1, 0, 0, 0]);
      page(t).jumpTo(0);
      await t.pumpAndSettle();
      expect(sections(t), [1, 0, 0, 0]);
    });

    testWidgets('are all shown at the end of the page', (t) async {
      await open(t);
      page(t).jumpTo(page(t).maxScrollExtent);
      await t.pumpAndSettle();
      expect(sections(t), [1, 1, 1, 1]);
    });

    testWidgets('are all shown at once on a screen that fits the page', (t) async {
      await open(t, size: const Size(1280, 4400));
      expect(page(t).maxScrollExtent, 0);
      expect(sections(t), [1, 1, 1, 1]);
    });

    testWidgets('appear when the window is made taller', (t) async {
      await open(t);
      expect(sections(t), [0, 0, 0, 0]);
      t.view.physicalSize = const Size(360, 6000);
      await t.pumpAndSettle();
      expect(sections(t), [1, 1, 1, 1]);
    });

    testWidgets('are never hidden for people who asked for less motion', (t) async {
      await open(t, still: true);
      expect(sections(t), [1, 1, 1, 1]);
    });

    testWidgets('the barangay map comes before the staff side, and the sample button is not a main action', (t) async {
      await open(t, size: const Size(1280, 4400));
      final map = t.getTopLeft(find.text('One health unit, 23 barangays')).dy;
      final sides = t.getTopLeft(find.text('One system, two sides')).dy;
      expect(map, lessThan(sides));
      final next = find.text('Next station');
      expect(find.ancestor(of: next, matching: find.byWidgetPredicate((w) => w is OutlinedButton)), findsOne);
      expect(find.ancestor(of: next, matching: find.byWidgetPredicate((w) => w is FilledButton)), findsNothing);
    });

    testWidgets('the questions open the display only once, and the help link lines up with the heading', (t) async {
      await open(t, size: const Size(1280, 4400));
      // The live card has the queue display link; the questions do not repeat it.
      expect(find.text('Open the queue display'), findsOneWidget);
      final link = find.ancestor(
        of: find.text('More help: booking, queue numbers, privacy'),
        matching: find.byType(TextButton),
      );
      final text = t.getTopLeft(find.text('More help: booking, queue numbers, privacy')).dx;
      expect(text, t.getTopLeft(find.text('Questions before you start')).dx);
      expect(t.getSize(link).height, greaterThanOrEqualTo(40));
    });

    testWidgets('can be read by a screen reader before they are shown', (t) async {
      final handle = t.ensureSemantics();
      await open(t);
      expect(sections(t), [0, 0, 0, 0]);
      expect(find.semantics.byLabel('One number for the whole visit'), findsOne);
      handle.dispose();
    });
  });
}
