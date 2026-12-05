// The fixes from the round 7 design review of the admin pages: each test is one finding.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
import 'package:intakequeue_app/features/admin/audit_log/audit_log_screen.dart';
import 'package:intakequeue_app/features/admin/widgets/record_editor.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<SampleAdminSource> open(WidgetTester t, String route, {SampleAdminSource? using}) async {
  t.view.physicalSize = const Size(1400, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final source = using ?? SampleAdminSource();
  await t.pumpWidget(
    IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), admin: source),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(route);
  await t.pumpAndSettle();
  return source;
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.tap(f.first);
  await t.pumpAndSettle();
}

Finder button(String label) => find.widgetWithText(FilledButton, label);
Finder dropdown(String label) => find.widgetWithText(DropdownMenuFormField<String>, label);

Future<void> pick(WidgetTester t, String label, String choice) async {
  await tap(t, dropdown(label));
  await tap(t, find.text(choice).last);
}

/// Sample data where an update waits until [done] is completed, to see the form while it saves.
class _SlowUpdate extends SampleAdminSource {
  final done = Completer<void>();

  @override
  Future<void> update(String table, DbRow key, DbRow values) async {
    await done.future;
    return super.update(table, key, values);
  }
}

/// Sample data where every update fails, as when the connection is gone.
class _UpdateFails extends SampleAdminSource {
  @override
  Future<void> update(String table, DbRow key, DbRow values) async =>
      throw const AdminException('Sample failure: not saved.');
}

void main() {
  test('a time can be typed the way the tables show it, or in 24-hour form', () {
    expect(clockValue('1:30 PM'), '13:30');
    expect(clockValue('1:30pm'), '13:30');
    expect(clockValue('8 am'), '08:00');
    expect(clockValue('12:00 PM'), '12:00');
    expect(clockValue('12:15 AM'), '00:15');
    expect(clockValue('13:30'), '13:30');
    expect(clockValue('8:05'), '08:05');
    for (final bad in ['8', '13:30 PM', '25:00', '7:60', 'noon', '']) {
      expect(clockValue(bad), isNull, reason: bad);
    }
  });

  test('the audit log takes a patient number typed short', () {
    expect(patientNoFrom('123'), 'P-000123');
    expect(patientNoFrom('p123'), 'P-000123');
    expect(patientNoFrom(' p-000123 '), 'P-000123');
    expect(patientNoFrom('Cruz'), 'CRUZ');
  });

  testWidgets('a report threshold of 0 reads as Off', (t) async {
    await open(t, Routes.adminSettings);
    expect(find.text('Off: every count shown'), findsOneWidget);
  });

  testWidgets('a day that already has hours is caught in the form', (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tap(t, find.widgetWithText(OutlinedButton, 'Set hours for a day'));
    await pick(t, 'Day *', 'Monday');
    await tap(t, button('Save'));
    expect(find.text('Monday already has hours. Edit that row instead.'), findsOneWidget);
    expect((await source.rows('rhu_hours')).length, 7, reason: 'nothing saved');
  });

  testWidgets('a slot change on a day the slot does not run is caught', (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tap(t, find.widgetWithText(OutlinedButton, 'Close or change a slot'));
    await pick(t, 'Slot *', 'General Consultation, Monday 8:00 AM · slot 8:00 AM to 9:00 AM');
    // 9 Dec 2026 is a Wednesday.
    await t.enterText(find.widgetWithText(TextFormField, 'Date *'), '2026-12-09');
    await t.enterText(find.widgetWithText(TextFormField, 'Reason *'), 'Training');
    await tap(t, button('Save'));
    expect(find.text('This slot runs on Mondays; 9 Dec 2026 is a Wednesday. Pick a Monday'), findsOneWidget);
    expect(await source.rows('slot_overrides'), isEmpty);
  });

  testWidgets('Esc does nothing while a form is saving', (t) async {
    final source = _SlowUpdate();
    await open(t, Routes.adminSettings, using: source);
    await t.tap(find.byTooltip('Edit Booking window'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Days ahead *'), '60');
    await t.tap(button('Save'));
    await t.pump();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.byType(AlertDialog), findsOneWidget, reason: 'still saving: the form stays to show how it ends');
    expect(find.text('Discard your changes?'), findsNothing);
    source.done.complete();
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a possible duplicate shows enough to decide, and links to each full record', (t) async {
    await open(t, Routes.adminDuplicates);
    for (final label in ['Birthdate', 'Sex', 'Barangay', 'Contact', 'Login', 'Visits']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.textContaining('(differs)'), findsWidgets, reason: 'the two barangays are not the same');
    await tap(t, find.widgetWithText(TextButton, 'Open the full record of P-0002'));
    expect(
      GoRouter.of(t.element(find.byType(Scaffold).first)).state.uri.toString(),
      '${Routes.adminPatients}?no=P-0002&from=%2Fadmin%2Fduplicates',
    );
  });

  testWidgets('bookings to reschedule show a contact number and link to the patient', (t) async {
    await open(t, Routes.adminSchedules);
    expect(find.text('Contact'), findsWidgets);
    expect(find.text('0900 000 0000'), findsWidgets);
    expect(find.byTooltip('Open the record of Ana Reyes'), findsOneWidget);
  });

  testWidgets('a move that fails says so inside the route card, by the arrows that were clicked', (t) async {
    await open(t, Routes.adminServices, using: _UpdateFails());
    await tap(t, find.byTooltip('Move Vital Signs down').first);
    final route = find.ancestor(of: find.text('Route of General Consultation'), matching: find.byType(RecordSection));
    expect(find.descendant(of: route, matching: find.textContaining('Sample failure')), findsOneWidget);
  });
}
