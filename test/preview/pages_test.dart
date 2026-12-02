import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/preview/app.dart';
import 'package:intakequeue_app/preview/session.dart';
import 'package:intakequeue_app/preview/widgets/shells.dart';
import 'package:material_ui/material_ui.dart';

Future<void> open(WidgetTester t, String route, [Size size = const Size(1280, 4000)]) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(PreviewApp(key: UniqueKey(), initialRoute: route));
  await t.pumpAndSettle();
}

Future<void> press(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label).last);
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

Future<void> choose(WidgetTester t, String label, String option) async {
  await press(t, label);
  await press(t, option);
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  for (final size in const [Size(1280, 800), Size(900, 700), Size(360, 740)]) {
    testWidgets('every page opens at ${size.width.toInt()} px', (t) async {
      for (final route in routes.keys) {
        await open(t, route, size);
        expect(t.takeException(), isNull, reason: route);
        expect(find.text('Page not found'), findsNothing, reason: route);
      }
    });
  }

  test('every menu item has a page', () {
    for (final items in [patientMenu, for (final r in StaffRole.values) ...staffMenu(r).values]) {
      for (final i in items) {
        expect(routes, contains(i.route));
      }
    }
  });

  test('menus follow the roles', () {
    List<String> of(StaffRole r) => [for (final g in staffMenu(r).values) for (final i in g) i.route];
    expect(of(StaffRole.admin), isNot(contains('/staff/station')));
    expect(of(StaffRole.frontDesk).where((r) => r.startsWith('/admin')), isEmpty);
    expect(of(StaffRole.healthStaff).where((r) => r.startsWith('/admin')), isEmpty);
  });

  testWidgets('unknown address', (t) async {
    await open(t, '/nope');
    expect(find.text('Page not found'), findsOneWidget);
  });

  testWidgets('registration needs consent, valid fields, and a guardian below 18', (t) async {
    await open(t, '/patient/register');
    expect(field('First name *'), findsNothing);
    await press(t, 'I agree');
    await press(t, 'Create account');
    expect(find.text('First name is required'), findsOneWidget);
    await t.enterText(field('Birthdate *'), '2090-01-01');
    await press(t, 'Create account');
    expect(find.text('Cannot be in the future'), findsOneWidget);
    await t.enterText(field('Birthdate *'), '2000-02-31');
    await press(t, 'Create account');
    expect(find.text('Use YYYY-MM-DD'), findsOneWidget);
    final now = DateTime.now();
    await t.enterText(field('Birthdate *'), '${now.year - 10}-01-01');
    await t.pumpAndSettle();
    expect(field('Guardian name *'), findsOneWidget);
    await t.enterText(field('Birthdate *'), '1990-01-01');
    await t.pumpAndSettle();
    expect(field('Guardian name *'), findsNothing);
  });

  testWidgets('declining consent saves nothing', (t) async {
    await open(t, '/patient/register');
    await press(t, 'I do not agree');
    expect(find.text('Registration stopped'), findsOneWidget);
  });

  testWidgets('booking from purpose to confirmation', (t) async {
    await open(t, '/patient/book');
    await press(t, 'Continue');
    expect(find.textContaining('Step 1'), findsOneWidget);
    await press(t, 'Sample Patient');
    await press(t, 'Continue');
    await press(t, 'Continue');
    expect(find.text('Purpose of the visit is required'), findsOneWidget);
    await choose(t, 'Purpose of the visit *', 'Animal bite, new');
    expect(find.textContaining('come to the RHU at once'), findsOneWidget);
    await choose(t, 'Animal bite, new', 'Tooth problem');
    expect(find.textContaining('come to the RHU at once'), findsNothing);
    expect(find.text('Dental'), findsOneWidget);
    await press(t, 'Continue');
    final d = DateTime.now().add(const Duration(days: 3));
    await t.enterText(field('Date *'), d.toIso8601String().substring(0, 10));
    await t.pumpAndSettle();
    await press(t, '8:00-9:00 AM (full)');
    await press(t, 'Continue');
    expect(find.textContaining('Step 3'), findsOneWidget);
    await press(t, '9:00-10:00 AM (3 left)');
    await press(t, 'Continue');
    await press(t, 'Back');
    expect(find.textContaining('Step 3'), findsOneWidget);
    await press(t, 'Continue');
    await press(t, 'Confirm appointment');
    expect(find.text('You are booked'), findsOneWidget);
    expect(find.text('9:24 AM'), findsOneWidget);
  });

  testWidgets('check-in needs identity, and a guardian for a minor', (t) async {
    await open(t, '/staff/checkin');
    await t.enterText(field('Reference number'), 'IQ-000140');
    await press(t, 'Search');
    await t.tap(find.text('Verify').at(1));
    await t.pumpAndSettle();
    FilledButton button() => t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Check in'));
    expect(button().onPressed, isNull);
    await press(t, 'Name matches the booking');
    await press(t, 'Birthdate matches the booking');
    expect(button().onPressed, isNull);
    await press(t, 'Guardian is present (below 18)');
    expect(button().onPressed, isNotNull);
  });

  testWidgets('walk-in: find, purpose, number', (t) async {
    await open(t, '/staff/walkin');
    await t.enterText(field('Name or patient number *'), 'Sample');
    await press(t, 'Search');
    await t.tap(find.text('Select').first);
    await t.pumpAndSettle();
    await choose(t, 'Purpose of the visit *', 'Get prescribed medicine');
    await press(t, 'Generate queue number');
    expect(find.textContaining('T-017'), findsOneWidget);
  });

  testWidgets('station: call, recall, skip, serve, range check, complete', (t) async {
    await open(t, '/staff/station');
    await press(t, 'Call next');
    expect(find.text('Now calling'), findsOneWidget);
    await press(t, 'Recall');
    await press(t, 'Skip');
    expect(find.text('Put back in line'), findsOneWidget);
    await press(t, 'Call next');
    await press(t, 'Patient is here: start service');
    await t.enterText(field('Temperature (°C)'), '375');
    await press(t, 'Save and complete step');
    expect(find.textContaining('Must be from'), findsOneWidget);
    await t.enterText(field('Temperature (°C)'), '37.5');
    await press(t, 'Save and complete step');
    expect(find.text('Call next'), findsOneWidget);
  });

  testWidgets('every station form opens, wide and on a phone', (t) async {
    for (final size in const [Size(1280, 9000), Size(360, 20000)]) {
      for (final s in ['Station 1: Vital Signs', 'Station 2: PhilHealth and Assessment', 'Station 3: Consultation', 'Station 4: Pharmacy']) {
        await open(t, '/staff/station', size);
        if (!s.startsWith('Station 1')) await choose(t, 'Station 1: Vital Signs', s);
        await press(t, 'Call next');
        await press(t, 'Patient is here: start service');
        for (var i = 1; i < find.byType(ExpansionTile).evaluate().length; i++) {
          final tile = find.byType(ExpansionTile).at(i);
          await t.tap(find.descendant(of: tile, matching: find.byType(ListTile)).first);
          await t.pumpAndSettle();
        }
        expect(t.takeException(), isNull, reason: s);
      }
    }
  });

  testWidgets('dialogs fit a phone', (t) async {
    for (final (route, button) in const [
      ('/staff/disruptions', 'Start a disruption'),
      ('/admin/services', 'Add'),
      ('/admin/staff', 'Create account'),
      ('/patient/privacy', 'New request'),
    ]) {
      await open(t, route, const Size(360, 740));
      await press(t, button);
      expect(find.byType(AlertDialog), findsOneWidget, reason: route);
      expect(t.takeException(), isNull, reason: route);
    }
  });

  testWidgets('phone menu opens and moves between pages', (t) async {
    await open(t, '/patient', const Size(360, 1200));
    await t.tap(find.byTooltip('Open navigation menu'));
    await t.pumpAndSettle();
    await press(t, 'My profile');
    expect(find.textContaining('P-000001'), findsOneWidget);
  });
}
