// The fixes from the round 4 design review of the admin pages: each test is one finding.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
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

/// Picks [choice] in the dropdown labelled [label]. The menu entry is the last of the texts.
Future<void> pick(WidgetTester t, String label, String choice) async {
  await tap(t, dropdown(label));
  await tap(t, find.text(choice).last);
}

/// Sample data where the [nth] insert into [table] fails once, as when the connection drops part-way.
class _InsertFailsOnce extends SampleAdminSource {
  _InsertFailsOnce(this.table, this.nth);
  final String table;
  final int nth;
  int _count = 0;

  @override
  Future<void> insert(String table, DbRow values) async {
    if (table == this.table && ++_count == nth) throw const AdminException('Sample failure: not saved.');
    return super.insert(table, values);
  }
}

/// Sample data where adding many rows fails the first time only.
class _InsertAllFailsOnce extends SampleAdminSource {
  bool failed = false;

  @override
  Future<void> insertAll(String table, List<DbRow> values) async {
    if (!failed) {
      failed = true;
      throw const AdminException('Sample failure: not saved.');
    }
    return super.insertAll(table, values);
  }
}

/// Sample data where adding rows in bulk (the slots) always fails, as when the connection is gone.
class _InsertAllFails extends SampleAdminSource {
  @override
  Future<void> insertAll(String table, List<DbRow> values) async =>
      throw const AdminException('Sample failure: not saved.');
}

/// Sample data where a delete or a temporary password waits until [done] is completed.
class _Slow extends SampleAdminSource {
  final done = Completer<void>();

  @override
  Future<void> delete(String table, DbRow key) async {
    await done.future;
    return super.delete(table, key);
  }

  @override
  Future<String> temporaryPassword(int patientId) async {
    await done.future;
    return super.temporaryPassword(patientId);
  }
}

void main() {
  setUpAll(() async {
    await (FontLoader('Familjen')..addFont(rootBundle.load('assets/fonts/FamiljenGrotesk.ttf'))).load();
    await (FontLoader('Atkinson')
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')))
        .load();
  });

  testWidgets('a locked dropdown is greyed out and says why, so it never looks changed', (t) async {
    await open(t, Routes.adminServices);
    await tap(t, find.byTooltip('Edit step 1 (Vital Signs) of General Consultation'));
    final station = t.widget<DropdownMenu<String>>(
      find.descendant(of: dropdown('Station *'), matching: find.byType(DropdownMenu<String>)),
    );
    expect(station.enabled, isFalse);
    expect(find.text('To use another station here, delete this step and add a new one.'), findsOneWidget);
  });

  testWidgets('a holiday: the service can be set back to Whole RHU; hours show only for Special hours', (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tap(t, find.widgetWithText(OutlinedButton, 'Add a holiday or closure'));
    await t.enterText(find.widgetWithText(TextFormField, 'Date *'), '2027-06-14');
    await pick(t, 'Type *', 'Holiday');
    expect(find.widgetWithText(TextFormField, 'Opens'), findsNothing);
    await pick(t, 'Type *', 'Special hours');
    expect(find.widgetWithText(TextFormField, 'Opens'), findsOneWidget);
    await pick(t, 'Type *', 'Holiday');
    expect(find.widgetWithText(TextFormField, 'Opens'), findsNothing);

    await pick(t, 'Applies to', 'General Consultation');
    await pick(t, 'Applies to', 'Whole RHU');
    await t.enterText(find.widgetWithText(TextFormField, 'Reason *'), 'Sample holiday');
    await tap(t, button('Save'));
    final saved = (await source.rows('calendar_exceptions')).where((r) => r['reason'] == 'Sample holiday').single;
    expect(saved['service_id'], isNull);
    expect(saved['opens_at'], isNull);
  });

  testWidgets('a closed day asks for no hours, and its hours are saved empty', (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tap(t, find.byTooltip('Edit Friday'));
    expect(find.widgetWithText(TextFormField, 'Opens'), findsOneWidget);
    await tap(t, find.widgetWithText(CheckboxListTile, 'Open on this day'));
    expect(find.widgetWithText(TextFormField, 'Opens'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'Lunch starts (optional)'), findsNothing);
    await tap(t, button('Save'));
    final friday = (await source.rows('rhu_hours', equals: {'weekday': 5})).single;
    expect((friday['is_open'], friday['opens_at'], friday['lunch_start']), (false, null, null));
  });

  testWidgets("one day's hours are copied to other days in one form", (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tap(t, find.byTooltip('More for Monday'));
    await tap(t, find.text('Copy hours to days'));
    expect(find.text('Now: Closed'), findsNWidgets(2), reason: 'Saturday and Sunday');
    await tap(t, find.widgetWithText(CheckboxListTile, 'Saturday'));
    await tap(t, button('Copy to 1 day'));
    final saturday = (await source.rows('rhu_hours', equals: {'weekday': 6})).single;
    expect((saturday['is_open'], saturday['opens_at'], saturday['closes_at']), (true, '08:00:00', '17:00:00'));
    expect(find.text('Hours copied to 1 day.'), findsOneWidget);
  });

  testWidgets('Copy to days that fails part-way gives the half-copied day its slots on the retry', (t) async {
    final source = _InsertAllFailsOnce();
    await open(t, Routes.adminSchedules, using: source);
    await tap(t, find.byTooltip('More for General Consultation, Monday 8:00 AM'));
    await tap(t, find.text('Copy to days'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Tuesday'));
    await tap(t, button('Copy to 1 day'));
    expect(find.text('Sample failure: not saved.'), findsOneWidget);

    await tap(t, button('Copy to 1 day'));
    final tuesdays = await source.rows('service_schedules', equals: {'weekday': 2});
    expect(tuesdays, hasLength(1), reason: 'the retry does not copy the day twice');
    expect(await source.rows('schedule_slots', equals: {'schedule_id': tuesdays.single['id']}), hasLength(2));
    expect(find.text('Copied to 1 day.'), findsOneWidget);
  });

  testWidgets('Copy to days cancelled after a schedule was added without slots reloads and offers Undo', (t) async {
    final source = _InsertAllFails();
    await open(t, Routes.adminSchedules, using: source);
    await tap(t, find.byTooltip('More for General Consultation, Monday 8:00 AM'));
    await tap(t, find.text('Copy to days'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Tuesday'));
    await tap(t, button('Copy to 1 day'));
    expect(find.text('Sample failure: not saved.'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));

    // The schedule without slots exists, and the page says so and offers Undo instead of hiding it.
    expect(await source.rows('service_schedules', equals: {'weekday': 2}), hasLength(1));
    expect(find.text('A schedule was added without its slots.'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Undo'));
    expect(await source.rows('service_schedules', equals: {'weekday': 2}), isEmpty);
  });

  testWidgets('an approval that fails part-way through the stations finishes on the retry', (t) async {
    // The second station fails to save; the retry must not add the first one again.
    final source = _InsertFailsOnce('staff_station_assignments', 2);
    await open(t, Routes.adminStaff, using: source);
    final before = (await source.rows('staff_station_assignments')).length;
    await tap(t, button('Approve'));
    await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
    await tap(t, find.text('Health staff').last);
    await tap(t, find.widgetWithText(CheckboxListTile, 'Vital Signs'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Assessment'));
    await tap(t, button('Approve account'));
    expect(find.textContaining('is approved and can log in, but the stations were not saved'), findsOneWidget);

    await tap(t, button('Approve account'));
    expect(find.text('Waiting for approval (0)'), findsOneWidget);
    final open_ = [
      for (final r in await source.rows('staff_station_assignments'))
        if (r['ended_at'] == null) (r['staff_id'], r['station_id']),
    ];
    expect(open_.length, before + 2);
    expect(open_.toSet().length, open_.length, reason: 'no station twice');
  });

  testWidgets('the Stations dialog keeps one station, and Esc asks before throwing a swap away', (t) async {
    await open(t, Routes.adminStaff);
    await tap(t, find.widgetWithText(OutlinedButton, 'Stations'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Consultation'));
    expect(find.text('Pick at least one station, so their queue page is not empty.'), findsOneWidget);
    expect(t.widget<FilledButton>(button('Save stations')).onPressed, isNull);

    // A swap keeps the count the same, and still counts as a change.
    await tap(t, find.widgetWithText(CheckboxListTile, 'Vital Signs'));
    expect(t.widget<FilledButton>(button('Save stations')).onPressed, isNotNull);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
  });

  testWidgets('the grace period cannot be longer than the no-show cutoff', (t) async {
    await open(t, Routes.adminSettings);
    await tap(t, find.byTooltip('Edit Grace period for late patients'));
    await t.enterText(find.widgetWithText(TextFormField, 'Minutes *'), '45');
    await tap(t, button('Save'));
    expect(find.textContaining('Cannot be more than the No-show cutoff (30 minutes)'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextFormField, 'Minutes *'), '20');
    await tap(t, button('Save'));
    expect(find.text('Setting saved.'), findsOneWidget);
  });

  testWidgets('declining a privacy request keeps the identity check in its note', (t) async {
    final source = await open(t, Routes.adminDataRequests);
    // The second card is Delete my data (oldest first), whose identity was already checked.
    await tap(t, find.widgetWithText(OutlinedButton, 'Decline with a note').at(1));
    await t.enterText(find.widgetWithText(TextFormField, 'Reason *'), 'The patient changed their mind.');
    await tap(t, button('Decline'));
    final request = (await source.rows('data_privacy_requests', equals: {'id': 2})).single;
    expect(request['status'], 'rejected');
    expect(request['notes'], 'Identity checked: PhilHealth ID. The patient changed their mind.');
  });

  testWidgets('a column header sorts the table, and a second click turns the order around', (t) async {
    await open(t, Routes.adminStations);
    // The first of each name is the Station column; Consultation and Pharmacy are also a Type.
    double top(String text) => t.getTopLeft(find.text(text).first).dy;
    expect(top('Vital Signs') < top('Assessment'), isTrue, reason: 'the RHU order at first');
    await tap(t, find.text('Station').last);
    expect(top('Assessment') < top('Consultation') && top('Pharmacy') < top('Vital Signs'), isTrue);
    await tap(t, find.text('Station').last);
    expect(top('Vital Signs') < top('Assessment'), isTrue);
  });

  testWidgets('an empty route can copy the steps of another service', (t) async {
    final source = SampleAdminSource();
    for (final st in ['ST1', 'ST2', 'ST3', 'ST4']) {
      await source.delete('service_stations', {'service_id': 'SV03', 'station_id': st});
    }
    await open(t, Routes.adminServices, using: source);
    await tap(t, find.descendant(of: find.byTooltip('Route of Immunization'), matching: find.byType(TextButton)));
    await tap(t, find.widgetWithText(OutlinedButton, 'Copy the steps of another service'));
    await tap(t, dropdown('Copy the steps of *'));
    await tap(t, find.textContaining('General Consultation (Vital Signs').last);
    await tap(t, button('Copy the steps'));
    final route = await source.rows('service_stations', equals: {'service_id': 'SV03'}, orderBy: const ['step_order']);
    expect([for (final r in route) r['station_id']], ['ST1', 'ST2', 'ST3', 'ST4']);
    expect(find.text('Copied 4 steps to Immunization.'), findsOneWidget);
    expect(find.text('Copy the steps of another service'), findsNothing);
  });

  testWidgets('a switched-off move arrow says why', (t) async {
    await open(t, Routes.adminServices);
    expect(find.byTooltip('Vital Signs is already the first step'), findsWidgets);
    expect(find.byTooltip('Pharmacy is already the last step'), findsWidgets);
  });

  testWidgets('a delete shows that it is running, with the table buttons off', (t) async {
    final source = _Slow();
    await open(t, Routes.adminServices, using: source);
    await tap(
      t,
      find.descendant(
        of: find.byTooltip('Delete step 4 (Pharmacy) of General Consultation'),
        matching: find.byType(TextButton),
      ),
    );
    await t.tap(find.widgetWithText(FilledButton, 'Delete'));
    await t.pump();
    await t.pump();
    expect(find.text('Deleting step 4 (Pharmacy) of General Consultation…'), findsOneWidget);
    final edit = find.descendant(
      of: find.byTooltip('Edit step 1 (Vital Signs) of General Consultation'),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    expect(t.widget<ButtonStyleButton>(edit.first).onPressed, isNull);
    source.done.complete();
    await t.pumpAndSettle();
    expect(find.text('Deleted step 4 (Pharmacy) of General Consultation.'), findsOneWidget);
  });

  testWidgets('a temporary password shows that it is being made, and cannot be asked for twice', (t) async {
    final source = _Slow();
    await open(t, Routes.adminPatients, using: source);
    await t.enterText(find.widgetWithText(TextField, 'Name or patient number'), 'Ana');
    await tap(t, find.widgetWithText(FilledButton, 'Search'));
    await tap(t, find.text('Ana Reyes'));
    await tap(t, find.widgetWithText(OutlinedButton, 'Give a temporary password'));
    await t.tap(button('I checked the ID'));
    await t.pump();
    await t.pump();
    expect(find.text('Making a temporary password…'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Give a temporary password'), findsNothing);
    source.done.complete();
    await t.pumpAndSettle();
    expect(find.text('samplepw2468'), findsOneWidget);
  });
}
