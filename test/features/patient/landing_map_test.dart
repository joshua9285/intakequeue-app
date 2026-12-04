import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/core/i18n/language.dart';
import 'package:intakequeue_app/core/luisiana_shapes.dart';
import 'package:intakequeue_app/features/patient/landing/landing_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_session.dart';

const desktop = Size(1366, 768);
const whole = Rect.fromLTWH(0, 0, luisianaWidth, luisianaHeight);
final wholeMap = find.byIcon(Icons.zoom_out);
final map = find.descendant(
  of: find.byType(LandingMap),
  matching: find.byWidgetPredicate((w) => w is GestureDetector && w.onTapUp != null && w.child is ValueListenableBuilder),
);

BarangayShape shape(String name) => luisianaBarangays.firstWhere((b) => b.name == name);

Future<void> open(
  WidgetTester t, {
  Size size = desktop,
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
  await t.ensureVisible(map);
  await t.pumpAndSettle();
}

/// Taps the middle of [b] while [view] is the part of the map shown.
Future<void> tapOn(WidgetTester t, BarangayShape b, {Rect view = whole, bool settle = true}) async {
  final box = t.getRect(map);
  await t.tapAt(box.topLeft + (Offset(b.x, b.y) - view.topLeft) * (box.width / view.width));
  settle ? await t.pumpAndSettle() : await t.pump();
}

Finder notice(String name) => find.textContaining(RegExp('(Coming from $name\\?|^$name is in the town)'));

void main() {
  tearDown(() => LanguageController(AppLanguage.english));

  group('the part shown', () {
    for (final b in luisianaBarangays) {
      test('holds all of ${b.name}, closer than the whole map', () {
        final view = zoomTo(b);
        for (var i = 0; i < b.points.length; i += 2) {
          expect(view.contains(Offset(b.points[i], b.points[i + 1])), isTrue);
        }
        expect(view.width, inInclusiveRange(luisianaWidth / 8, luisianaWidth / 1.25));
        expect(view.width / view.height, closeTo(whole.width / whole.height, 0.001));
      });
    }
  });

  testWidgets('a barangay zooms in, inside the same map area', (t) async {
    await open(t);
    expect(wholeMap, findsNothing);
    final before = t.getRect(map);
    await tapOn(t, shape('San Luis'));
    expect(notice('San Luis'), findsOneWidget);
    expect(wholeMap, findsOneWidget);
    expect(t.getRect(map), before);
  });

  testWidgets('a tiny zone of the town center can be tapped once zoomed', (t) async {
    await open(t);
    await tapOn(t, shape('Sto. Tomas'));
    await tapOn(t, shape('Zone 5'), view: zoomTo(shape('Sto. Tomas')));
    expect(notice('Zone 5'), findsOneWidget);
    await tapOn(t, shape('Zone 2'), view: zoomTo(shape('Zone 5')));
    expect(notice('Zone 2'), findsOneWidget);
  });

  testWidgets('the same barangay again shows the whole map, and stays chosen', (t) async {
    await open(t);
    await tapOn(t, shape('San Luis'));
    await tapOn(t, shape('San Luis'), view: zoomTo(shape('San Luis')));
    expect(wholeMap, findsNothing);
    expect(notice('San Luis'), findsOneWidget);
    await tapOn(t, shape('San Jose'));
    expect(notice('San Jose'), findsOneWidget, reason: 'taps land on the whole map again');
  });

  testWidgets('a tap outside the barangays shows the whole map', (t) async {
    await open(t);
    await tapOn(t, shape('San Salvador'));
    expect(wholeMap, findsOneWidget);
    final box = t.getRect(map);
    await t.tapAt(box.bottomLeft + const Offset(6, -6));
    await t.pumpAndSettle();
    expect(wholeMap, findsNothing);
    expect(notice('San Salvador'), findsOneWidget);
  });

  testWidgets('the button shows the whole map', (t) async {
    await open(t);
    await tapOn(t, shape('San Luis'));
    await t.tap(wholeMap);
    await t.pumpAndSettle();
    expect(wholeMap, findsNothing);
    expect(notice('San Luis'), findsOneWidget);
  });

  testWidgets('the list zooms too, for people who do not use the map', (t) async {
    await open(t);
    await t.tap(find.text('Find your barangay'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dela Paz').last);
    await t.pumpAndSettle();
    expect(wholeMap, findsOneWidget);
    await tapOn(t, shape('Dela Paz'), view: zoomTo(shape('Dela Paz')));
    expect(wholeMap, findsNothing);
  });

  testWidgets('moves smoothly, and can be changed on the way', (t) async {
    await open(t);
    await tapOn(t, shape('San Luis'), settle: false);
    await t.pump(const Duration(milliseconds: 300));
    expect(t.hasRunningAnimations, isTrue);
    await t.tap(wholeMap);
    await t.pumpAndSettle();
    await tapOn(t, shape('San Jose'));
    expect(notice('San Jose'), findsOneWidget);
  });

  testWidgets('goes at once for people who asked for less motion', (t) async {
    await open(t, still: true);
    await tapOn(t, shape('San Luis'), settle: false);
    await tapOn(t, shape('San Luis'), view: zoomTo(shape('San Luis')), settle: false);
    expect(wholeMap, findsNothing);
  });

  testWidgets('a phone can still scroll the page over the zoomed map', (t) async {
    await open(t, size: const Size(360, 740));
    await tapOn(t, shape('San Luis'));
    expect(wholeMap, findsOneWidget);
    final before = t.getTopLeft(map).dy;
    await t.drag(map, const Offset(0, -120));
    await t.pumpAndSettle();
    expect(t.getTopLeft(map).dy, lessThan(before));
    expect(wholeMap, findsOneWidget);
  });

  testWidgets('the button has a Filipino name and is big enough to tap', (t) async {
    await open(t, size: const Size(360, 740), language: AppLanguage.filipino);
    await tapOn(t, shape('San Luis'));
    expect(find.byTooltip('Ipakita ang buong mapa'), findsOneWidget);
    expect(t.getSize(find.ancestor(of: wholeMap, matching: find.byType(IconButton))).shortestSide, greaterThanOrEqualTo(48));
    expect(t.takeException(), isNull);
  });
}
