import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/data/repositories/connection_watch.dart';
import 'package:intakequeue_app/data/repositories/sample_patient_portal_source.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_session.dart';

/// What a patient sees when the RHU works on paper, or when their phone cannot reach the server.
void main() {
  Future<void> open(WidgetTester t, {SamplePatientPortalSource? portal, ConnectionWatch? connection}) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      IntakeQueueApp(
        session: FakeSession(const SessionSnapshot.patient()),
        portal: portal ?? SamplePatientPortalSource(),
        connection: connection,
      ),
    );
    await t.pumpAndSettle();
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.patient);
    await t.pumpAndSettle();
  }

  testWidgets('nothing extra is shown when all is well', (t) async {
    await open(t);
    expect(find.text('The RHU is working on paper for now'), findsNothing);
    expect(find.text("Can't reach the server"), findsNothing);
  });

  testWidgets('while the RHU works on paper, every patient page says to go to the front desk', (t) async {
    await open(t, portal: SamplePatientPortalSource()..onPaper = true);
    expect(find.text('The RHU is working on paper for now'), findsOneWidget);
    expect(find.textContaining('go to the front desk'), findsOneWidget);
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.patientQueue);
    await t.pumpAndSettle();
    expect(find.text('The RHU is working on paper for now'), findsOneWidget, reason: 'also on My queue');
  });

  testWidgets('the notice goes away by itself when the outage is closed', (t) async {
    final portal = SamplePatientPortalSource()..onPaper = true;
    await open(t, portal: portal);
    expect(find.text('The RHU is working on paper for now'), findsOneWidget);
    portal.onPaper = false;
    await t.pump(const Duration(seconds: 61));
    await t.pump();
    expect(find.text('The RHU is working on paper for now'), findsNothing);
  });

  testWidgets('a phone that cannot reach the server is told the numbers may be out of date', (t) async {
    var clock = DateTime(2026, 12, 3, 9);
    final watch = ConnectionWatch(ping: () async {}, now: () => clock);
    await open(t, connection: watch);
    expect(find.text("Can't reach the server"), findsNothing);
    watch.failed();
    clock = clock.add(const Duration(minutes: 6)); // past the 5 minutes the watch waits
    watch.failed();
    await t.pumpAndSettle();
    expect(find.text("Can't reach the server"), findsOneWidget);
    expect(find.textContaining('may be out of date'), findsOneWidget);
    watch.succeeded();
    await t.pumpAndSettle();
    expect(find.text("Can't reach the server"), findsNothing);
  });

  testWidgets('both notices fit the narrowest phone with text at 200%', (t) async {
    var clock = DateTime(2026, 12, 3, 9);
    final watch = ConnectionWatch(ping: () async {}, now: () => clock);
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await open(t, portal: SamplePatientPortalSource()..onPaper = true, connection: watch);
    t.view.physicalSize = const Size(320, 640);
    watch.failed();
    clock = clock.add(const Duration(minutes: 6));
    watch.failed();
    await t.pumpAndSettle();
    expect(find.text('The RHU is working on paper for now'), findsOneWidget);
    expect(find.text("Can't reach the server"), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'layout overflow');
  });
}
