import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/app/text_size.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_session.dart';

Future<void> open(WidgetTester t, SessionSnapshot who, String route, {Size size = const Size(1366, 900)}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearAllTestValues);
  await t.pumpWidget(IntakeQueueApp(key: UniqueKey(), session: FakeSession(who)));
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(route);
  await t.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  for (final (name, who, route) in [
    ('public page', const SessionSnapshot.guest(), Routes.landing),
    ('patient page', const SessionSnapshot.patient(), Routes.patient),
    ('staff page', staffSession(StaffRole.desk), Routes.desk),
  ]) {
    testWidgets('the text size can be chosen on a $name, at once, and is remembered', (t) async {
      await open(t, who, route);
      // "Display settings" in the top bar; on a narrow screen only its icon, beside Menu.
      final labelled = find.text('Display settings').evaluate().isNotEmpty;
      final before = labelled ? t.getSize(find.text('Display settings')).height : 0.0;
      await t.tap(labelled ? find.text('Display settings') : find.byTooltip('Display settings'));
      await t.pumpAndSettle();
      await t.tap(find.text('Extra large'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Done'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect((await TextSizeController.load()).value, TextSize.extraLarge);
      final again = find.text('Display settings').evaluate();
      if (labelled && again.isNotEmpty) {
        expect(t.getSize(find.text('Display settings').first).height, greaterThan(before));
      }
    });
  }

  testWidgets('it adds to the size of the device, up to 200%', (t) async {
    for (final (device, chosen, most) in [
      (1.0, TextSize.extraLarge, 1.3),
      (1.5, TextSize.large, 1.725),
      (1.9, TextSize.extraLarge, 2.0),
      (2.4, TextSize.extraLarge, 2.4),
    ]) {
      late double seen;
      await t.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(device)),
          child: TextSizeScope(
            controller: TextSizeController(chosen),
            child: TextSizeApplied(
              child: Builder(
                builder: (context) {
                  seen = MediaQuery.textScalerOf(context).scale(1);
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      expect(seen, closeTo(most, 0.001), reason: 'device $device, $chosen');
    }
  });
}
