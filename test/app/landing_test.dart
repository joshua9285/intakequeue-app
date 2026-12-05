import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/theme.dart';
import 'package:intakequeue_app/app/theme_mode.dart';
import 'package:intakequeue_app/core/widgets/public_bar.dart';
import 'package:intakequeue_app/features/patient/landing/landing_map.dart';
import 'package:intakequeue_app/features/patient/landing/landing_visit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_session.dart';

Future<void> openLanding(WidgetTester t, Size size, {ThemeController? theme, double textScale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(IntakeQueueApp(key: UniqueKey(), session: FakeSession(), theme: theme));
  await t.pumpAndSettle();
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

void main() {
  // Real fonts: the test font is much wider, so sizes would be wrong.
  setUpAll(() async {
    await (FontLoader('Familjen')..addFont(rootBundle.load('assets/fonts/FamiljenGrotesk.ttf'))).load();
    await (FontLoader('Atkinson')
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')))
        .load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('nothing overflows from a small phone to a wide screen, with large text too', (t) async {
    for (final width in [320.0, 360.0, 390.0, 600.0, 700.0, 768.0, 900.0, 999.0, 1000.0, 1100.0, 1366.0, 1920.0, 2560.0]) {
      for (final scale in [1.0, 1.6]) {
        await openLanding(t, Size(width, 760), textScale: scale);
        expect(t.takeException(), isNull, reason: '$width at text $scale');
      }
    }
  });

  testWidgets('both ways in and the live numbers are on the first screen of a laptop', (t) async {
    await openLanding(t, const Size(1366, 650));
    for (final label in ['Patient log in', 'Create patient account', 'Admin and staff log in', 'Now serving']) {
      expect(t.getBottomLeft(find.text(label).first).dy, lessThan(650), reason: label);
    }
  });

  testWidgets('a barangay can be chosen from the list', (t) async {
    await openLanding(t, const Size(1366, 900));
    await t.ensureVisible(find.byType(LandingMap));
    await t.pumpAndSettle();
    await t.tap(find.text('Find your barangay'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dela Paz').last);
    await t.pumpAndSettle();
    expect(find.textContaining('Coming from Dela Paz?'), findsOneWidget);
  });

  testWidgets('the top bar is on the right and leaves out what the landing page already has', (t) async {
    await openLanding(t, const Size(1366, 760));
    Finder inBar(String label) => find.descendant(of: find.byType(PublicBar), matching: find.text(label));
    expect(inBar('Queue Display'), findsNothing);
    expect(inBar('Log in'), findsNothing);
    // The back to top button does what Home would here.
    expect(inBar('Home'), findsNothing);
    final help = t.getCenter(inBar('Help')).dx;
    // One button for the language, text size and light or dark, first, then the pages.
    expect(inBar('Filipino'), findsNothing);
    final settings = t.getCenter(inBar('Display settings')).dx;
    expect(settings > 683 && settings < help, isTrue);

    await t.tap(inBar('Help'));
    await t.pumpAndSettle();
    // Away from the landing page the bar has Home, the queue display and log in again.
    expect(inBar('Queue Display'), findsOneWidget);
    expect(inBar('Log in'), findsOneWidget);
    await t.tap(inBar('Home'));
    await t.pumpAndSettle();
    expect(find.text('For patients'), findsOneWidget);
  });

  testWidgets('on a phone the bar has Help itself, not a menu holding only Help', (t) async {
    await openLanding(t, const Size(390, 760));
    Finder inBar(String label) => find.descendant(of: find.byType(PublicBar), matching: find.text(label));
    expect(inBar('Menu'), findsNothing);
    // A small phone has the icon alone; a larger one the words too.
    expect(find.descendant(of: find.byType(PublicBar), matching: find.byTooltip('Display settings')), findsOneWidget);
    expect(inBar('Display settings'), findsNothing);
    t.view.physicalSize = const Size(700, 900);
    await t.pumpAndSettle();
    expect(inBar('Display settings'), findsOneWidget);
    t.view.physicalSize = const Size(390, 760);
    await t.pumpAndSettle();
    await t.tap(inBar('Help'));
    await t.pumpAndSettle();
    // Away from the landing page there is more than one way to go, so the menu is back.
    expect(inBar('Menu'), findsOneWidget);
  });

  testWidgets('the footer has the ways in and the privacy line', (t) async {
    await openLanding(t, const Size(1366, 900));
    await t.ensureVisible(find.text('At the RHU'));
    await t.pumpAndSettle();
    expect(find.textContaining('RA 10173'), findsOneWidget);
    await t.tap(find.text('Forgot password?'));
    await t.pumpAndSettle();
    expect(find.text('For patients'), findsNothing);
  });

  testWidgets('the sample ticket moves through the stations', (t) async {
    await openLanding(t, const Size(1366, 3000));
    expect(find.text('Go to Vital Signs'), findsOneWidget);
    await t.tap(find.text('Next station'));
    await t.pumpAndSettle();
    expect(find.text('Station 2 of 4'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(LandingVisit), matching: find.text('Pharmacy')));
    await t.pumpAndSettle();
    expect(find.text('Start again'), findsOneWidget);
  });

  testWidgets('follows the device, and a chosen mode is remembered', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await openLanding(t, const Size(1366, 900));
    Brightness now() => Theme.of(t.element(find.text('For patients'))).brightness;
    expect(now(), Brightness.dark);
    await t.tap(find.text('Display settings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Light'));
    await t.pumpAndSettle();
    expect(now(), Brightness.light);
    expect((await ThemeController.load()).value, ThemeMode.light);
  });

  test('text colours reach 4.5:1 in both modes', () {
    for (final s in [AppTheme.light.colorScheme, AppTheme.dark.colorScheme]) {
      for (final (a, b) in [
        (s.onSurface, s.surface),
        (s.onSurfaceVariant, s.surface),
        (s.onSurfaceVariant, s.surfaceContainer),
        (s.secondary, s.surface),
        (s.secondary, s.surfaceContainer),
        (AppTheme.light.colorScheme.secondary, Palette.line),
        (AppTheme.light.colorScheme.onSurface, Palette.headerLight),
        (AppTheme.dark.colorScheme.onSurface, Palette.headerDark),
        (s.onPrimary, s.primary),
        (s.onInverseSurface, s.inverseSurface),
        (Colors.white, Palette.teal),
        (Palette.mist, Palette.ink),
        (Palette.night, Palette.sky),
      ]) {
        expect(contrast(a, b), greaterThanOrEqualTo(4.5), reason: '${s.brightness} $a on $b');
      }
    }
  });
}
