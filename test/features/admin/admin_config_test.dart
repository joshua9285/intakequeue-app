import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
import 'package:intakequeue_app/features/admin/widgets/record_editor.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<SampleAdminSource> open(WidgetTester t, String route, {SampleAdminSource? using}) async {
  t.view.physicalSize = const Size(1400, 1400);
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

Future<void> tapButton(WidgetTester t, String label) async {
  // Add is an outlined button, Save a filled one: any button with the label.
  final b = find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
  await t.ensureVisible(b.first);
  await t.tap(b.first);
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.tap(f.first);
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await (FontLoader('Familjen')..addFont(rootBundle.load('assets/fonts/FamiljenGrotesk.ttf'))).load();
    await (FontLoader('Atkinson')
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/AtkinsonHyperlegible-Bold.ttf')))
        .load();
  });

  testWidgets('Services page lists services and the route of each', (t) async {
    await open(t, Routes.adminServices);
    expect(find.text('Services and routes'), findsWidgets);
    expect(find.text('General Consultation'), findsWidgets);
    expect(find.text('Route of General Consultation'), findsOneWidget);
    expect(find.text('Sample data · nothing is saved'), findsOneWidget);
  });

  testWidgets('a new service needs a name and a queue letter; its code is made when left empty', (t) async {
    final source = await open(t, Routes.adminServices);
    await tapButton(t, 'Add a service');
    // The long form is grouped under small headings.
    for (final h in ['Name and queue', 'Booking', 'Consultation and urgency', 'Status']) {
      expect(find.text(h), findsOneWidget);
    }
    await tapButton(t, 'Save');
    expect(find.text('Name is required'), findsOneWidget);
    expect(find.text('Service code is required'), findsNothing);

    await t.enterText(find.widgetWithText(TextFormField, 'Name *'), 'Dental');
    await t.enterText(find.widgetWithText(TextFormField, 'Queue letter *'), 'dd');
    await tapButton(t, 'Save');
    expect(find.text('One or two capital letters'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextFormField, 'Queue letter *'), 'D');
    await tapButton(t, 'Save');
    // SV01 to SV03 exist, so the next code is SV04.
    final saved = (await source.rows('services')).where((r) => r['service_id'] == 'SV04');
    expect(saved.single['queue_prefix'], 'D');
    expect(saved.single['is_online_bookable'], isTrue);
    expect(find.widgetWithText(DataTable, 'Dental'), findsOneWidget);
  });

  testWidgets('deleting a route step names it, then says it was deleted', (t) async {
    final source = await open(t, Routes.adminServices);
    await tapButton(t, 'Delete');
    expect(find.text('Delete step 1 (Vital Signs) of General Consultation?'), findsOneWidget);
    await tapButton(t, 'Cancel');
    expect((await source.rows('service_stations')).length, 12);
    await tapButton(t, 'Delete');
    await tap(t, find.widgetWithText(FilledButton, 'Delete'));
    expect((await source.rows('service_stations')).length, 11);
    expect(find.text('Deleted step 1 (Vital Signs) of General Consultation.'), findsOneWidget);
  });

  testWidgets('each service has its own route; repeats are caught and Move down swaps two steps', (t) async {
    final source = await open(t, Routes.adminServices);
    // One route card at a time: the first service's, until Route on another row switches it.
    expect(find.text('Route of General Consultation'), findsOneWidget);
    await tap(t, find.descendant(of: find.byTooltip('Route of Prenatal Care'), matching: find.byType(TextButton)));
    expect(find.text('Route of Prenatal Care'), findsOneWidget);
    expect(find.text('Route of General Consultation'), findsNothing);
    await tap(
      t,
      find.descendant(of: find.byTooltip('Route of General Consultation'), matching: find.byType(TextButton)),
    );
    final route = find.ancestor(of: find.text('Route of General Consultation'), matching: find.byType(RecordSection));
    Finder inRoute(Finder f) => find.descendant(of: route, matching: f);

    // A station that is already in the route.
    await tap(t, inRoute(find.widgetWithText(OutlinedButton, 'Add a step')));
    expect(find.widgetWithText(TextFormField, '5'), findsOneWidget, reason: 'the next free step number');
    await tap(t, find.widgetWithText(DropdownMenuFormField<String>, 'Station *'));
    await tap(t, find.text('Vital Signs').last);
    await tapButton(t, 'Save');
    expect(find.text('This station is already a step of this route'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));

    // A step number that is already used.
    await tap(t, inRoute(find.widgetWithText(TextButton, 'Edit')).at(1));
    await t.enterText(find.widgetWithText(TextFormField, 'Step number *'), '1');
    await tapButton(t, 'Save');
    expect(find.text('Step 1 is already Vital Signs. Use Move up or Move down instead.'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));

    await tap(t, find.byTooltip('Move Vital Signs down').first);
    final rows = (await source.rows('service_stations')).where((r) => r['service_id'] == 'SV01');
    expect({for (final r in rows) r['station_id']: r['step_order']}, {'ST1': 2, 'ST2': 1, 'ST3': 3, 'ST4': 4});
    expect(find.text('Moved Vital Signs.'), findsOneWidget);
    expect(
      t
          .widget<IconButton>(
            find
                .ancestor(of: find.byTooltip('Assessment is already the first step'), matching: find.byType(IconButton))
                .first,
          )
          .onPressed,
      isNull,
      reason: 'now first, and the switched-off arrow says why',
    );
  });

  testWidgets('a schedule must end after it starts, and a slot must fit inside its schedule', (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tapButton(t, 'Add a schedule');
    await tap(t, find.widgetWithText(DropdownMenuFormField<String>, 'Service *'));
    await tap(t, find.text('Prenatal Care').last);
    await tap(t, find.widgetWithText(DropdownMenuFormField<String>, 'Day *'));
    await tap(t, find.text('Tuesday').last);
    await t.enterText(find.widgetWithText(TextFormField, 'Starts at *'), '16:00');
    await t.enterText(find.widgetWithText(TextFormField, 'Ends at *'), '08:00');
    await t.enterText(find.widgetWithText(TextFormField, 'Walk-ins a day *'), '10');
    await tapButton(t, 'Save');
    expect(find.text('Ends at must be after Starts at'), findsOneWidget);
    expect((await source.rows('service_schedules')).length, 1, reason: 'nothing saved');
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));

    await tapButton(t, 'Add a slot');
    await tap(t, find.byType(DropdownMenuFormField<String>).first);
    await tap(t, find.textContaining('General Consultation, Monday').last);
    await t.enterText(find.widgetWithText(TextFormField, 'Starts at *'), '15:30');
    await t.enterText(find.widgetWithText(TextFormField, 'Ends at *'), '17:00');
    await t.enterText(find.widgetWithText(TextFormField, 'Online places *'), '4');
    await tapButton(t, 'Save');
    expect(find.text('The slot must be within its schedule, 8:00 AM to 4:00 PM'), findsOneWidget);
  });

  testWidgets('a service cannot have a maximum age below its minimum age', (t) async {
    await open(t, Routes.adminServices);
    await tap(t, find.widgetWithText(TextButton, 'Edit').first);
    await t.enterText(find.widgetWithText(TextFormField, 'Minimum age'), '18');
    await t.enterText(find.widgetWithText(TextFormField, 'Maximum age'), '5');
    await tapButton(t, 'Save');
    expect(find.text('Maximum age cannot be below the minimum age'), findsOneWidget);
  });

  testWidgets('switching off a service warns which bookings it marks; Go back keeps the form', (t) async {
    final source = await open(t, Routes.adminServices);
    await tap(t, find.byTooltip('Edit General Consultation'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Active'));
    await tapButton(t, 'Save');
    expect(find.text('Bookings will need a new time'), findsOneWidget);
    expect(find.textContaining('1 upcoming booking on'), findsOneWidget);

    await tapButton(t, 'Go back');
    expect(find.text('Bookings will need a new time'), findsNothing);
    expect(find.text('Edit General Consultation'), findsOneWidget);
    expect((await source.rows('services', equals: {'service_id': 'SV01'})).single['is_active'], isTrue);

    await tapButton(t, 'Save');
    await tapButton(t, 'Save anyway');
    expect(find.text('Edit General Consultation'), findsNothing);
    expect((await source.rows('services', equals: {'service_id': 'SV01'})).single['is_active'], isFalse);
  });

  testWidgets('a change that touches no booking saves without a warning', (t) async {
    final source = await open(t, Routes.adminServices);
    await tap(t, find.byTooltip('Edit Immunization'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Active'));
    await tapButton(t, 'Save');
    expect(find.text('Bookings will need a new time'), findsNothing);
    expect((await source.rows('services', equals: {'service_id': 'SV03'})).single['is_active'], isFalse);
  });

  testWidgets('Edit and Delete in a table say which row they act on', (t) async {
    await open(t, Routes.adminSchedules);
    expect(find.byTooltip('Edit General Consultation, Monday 8:00 AM'), findsOneWidget);
    expect(find.byTooltip('Edit the 8:00 AM to 9:00 AM slot'), findsOneWidget);
  });

  testWidgets('Mark all confirmed asks first, then confirms every open value at once', (t) async {
    final source = await open(t, Routes.adminSettings);
    await tapButton(t, 'Mark all confirmed');
    expect(find.text('Mark all 5 as confirmed?'), findsOneWidget);
    expect(find.textContaining('Only when RHU Luisiana has confirmed each of these'), findsOneWidget);
    await tapButton(t, 'Mark confirmed');
    final statuses = {for (final r in await source.rows('system_settings')) r['status']};
    expect(statuses, {'confirmed'});
    expect(find.text('All 5 confirmed by RHU Luisiana.'), findsOneWidget);
    expect(find.text('Mark all confirmed'), findsNothing);
  });

  testWidgets('a long list gets a filter box', (t) async {
    // All 24 barangay rows, as in the database.
    final source = SampleAdminSource();
    final have = (await source.rows('ref_barangay')).length;
    for (var i = have; i < 24; i++) {
      await source.insert('ref_barangay', {
        'psgc10': '04034159${i.toString().padLeft(2, '0')}',
        'barangay_name': 'San Sample $i',
        'is_poblacion': false,
        'sort_order': i + 1,
      });
    }
    await open(t, Routes.adminLists, using: source);
    // The 24 barangays have one; the short lists do not.
    expect(find.widgetWithText(TextField, 'Filter this list'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Filter this list'), 'san ');
    await t.pumpAndSettle();
    expect(find.textContaining('of 24 shown'), findsOneWidget);
    expect(find.text('Zone 1'), findsNothing);
    await t.enterText(find.widgetWithText(TextField, 'Filter this list'), 'nowhere');
    await t.pumpAndSettle();
    expect(find.text('Nothing in this list matches "nowhere".'), findsOneWidget);
  });

  testWidgets('a weekly schedule is copied to other days with its slots', (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tap(t, find.byTooltip('More for General Consultation, Monday 8:00 AM'));
    await tap(t, find.text('Copy to days'));
    expect(find.textContaining('and its 2 slots'), findsOneWidget);
    // Monday is the schedule itself, so it is not offered.
    expect(find.widgetWithText(CheckboxListTile, 'Monday'), findsNothing);
    await tap(t, find.widgetWithText(CheckboxListTile, 'Tuesday'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Wednesday'));
    await tap(t, find.widgetWithText(FilledButton, 'Copy to 2 days'));
    final schedules = await source.rows('service_schedules', orderBy: const ['weekday']);
    expect([for (final s in schedules) s['weekday']], [1, 2, 3]);
    final tuesday = schedules[1];
    expect((tuesday['service_id'], tuesday['starts_at'], tuesday['walk_in_capacity']), ('SV01', '08:00:00', 20));
    expect((await source.rows('schedule_slots', equals: {'schedule_id': tuesday['id']})).length, 2);
    expect(find.text('Copied to 2 days.'), findsOneWidget);

    // Tuesday now has it: offered again, it is greyed out.
    await tap(t, find.byTooltip('More for General Consultation, Monday 8:00 AM'));
    await tap(t, find.text('Copy to days'));
    expect(find.text('Already has this schedule'), findsNWidgets(2));
  });

  testWidgets('Make slots fills a schedule every so many minutes, around lunch and existing slots', (t) async {
    final source = await open(t, Routes.adminSchedules);
    await tap(t, find.byTooltip('More for General Consultation, Monday 8:00 AM'));
    await tap(t, find.text('Make slots'));
    // 8:00 AM to 4:00 PM by the hour: 8 and 9 exist, 12 is lunch, so 10, 11, 1, 2, 3 are made.
    await t.enterText(find.widgetWithText(TextFormField, 'Minutes per slot *'), '60');
    await t.enterText(find.widgetWithText(TextFormField, 'Online places per slot *'), '4');
    await tap(t, find.widgetWithText(FilledButton, 'Make slots'));
    final slots = await source.rows('schedule_slots', equals: {'schedule_id': 1});
    expect([for (final s in slots) minutesOf(s['starts_at'])! ~/ 60]..sort(), [8, 9, 10, 11, 13, 14, 15]);
    expect(find.text('Made 5 slots.'), findsOneWidget);

    // Nothing more fits: the form says so instead of making nothing.
    await tap(t, find.byTooltip('More for General Consultation, Monday 8:00 AM'));
    await tap(t, find.text('Make slots'));
    await t.enterText(find.widgetWithText(TextFormField, 'Minutes per slot *'), '60');
    await tap(t, find.widgetWithText(FilledButton, 'Make slots'));
    expect(find.text('No new slot of this length fits. Try fewer minutes.'), findsOneWidget);
  });

  testWidgets('Stations page shows the four RHU stations in order', (t) async {
    await open(t, Routes.adminStations);
    for (final s in ['Vital Signs', 'Assessment', 'Consultation', 'Pharmacy']) {
      expect(find.text(s), findsWidgets);
    }
    // One line about RHU confirmation instead of "To confirm" in every row; Actions is the first column.
    expect(find.textContaining('None confirmed by RHU Luisiana yet'), findsOneWidget);
    expect(find.text('To confirm'), findsNothing);
    final table = t.widget<DataTable>(find.byType(DataTable));
    expect((table.columns.first.label as Text).data, 'Actions');
  });

  testWidgets('confirming a station updates the RHU line', (t) async {
    await open(t, Routes.adminStations);
    await tapButton(t, 'Edit');
    expect(find.text('Edit Vital Signs'), findsOneWidget);
    await t.tap(find.widgetWithText(DropdownMenuFormField<String>, 'RHU confirmation *'));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmed').last);
    await t.pumpAndSettle();
    await tapButton(t, 'Save');
    expect(find.text('3 of 4 still to confirm with RHU Luisiana: Assessment, Consultation, Pharmacy.'), findsOneWidget);
  });

  testWidgets('Schedules page shows schedules, slots and hours', (t) async {
    await open(t, Routes.adminSchedules);
    // Each card, and its jump link at the top.
    for (final name in [
      'Weekly schedules',
      'Online time slots',
      'Changes on one date',
      'RHU hours',
      'Holidays and closures',
    ]) {
      expect(find.text(name), findsNWidgets(2), reason: name);
    }
    expect(find.text('Monday'), findsWidgets);
  });

  testWidgets('Lists page shows priority groups, diagnosis categories and barangays', (t) async {
    await open(t, Routes.adminLists);
    expect(find.text('Senior citizen'), findsOneWidget);
    expect(find.text('Dengue'), findsOneWidget);
    expect(find.text('San Jose'), findsOneWidget);
    expect(find.text('Purposes of visit'), findsOneWidget);
  });

  testWidgets('a setting has a plain name, a unit and realistic limits, and keeps its type when edited', (t) async {
    final source = await open(t, Routes.adminSettings);
    expect(find.text('Booking window'), findsOneWidget);
    expect(find.text('30 days'), findsOneWidget);
    // The RHU status is one line above the rules, not words beside each value.
    expect(find.text('None confirmed by RHU Luisiana yet.'), findsOneWidget);
    expect(find.text('To confirm'), findsNothing);
    await t.tap(find.byTooltip('Edit Booking window'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Days ahead *'), '500');
    await tapButton(t, 'Save');
    expect(find.text('At most 365'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Days ahead *'), '45');
    await tapButton(t, 'Save');
    final row = (await source.rows('system_settings')).firstWhere((r) => r['setting_key'] == 'booking_window_days');
    expect(row['setting_value'], 45);
    expect(find.text('45 days'), findsOneWidget);
  });

  testWidgets('Esc closes an untouched form at once, and asks before throwing away what was typed', (t) async {
    final source = await open(t, Routes.adminServices);
    await tapButton(t, 'Add a service');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);

    await tapButton(t, 'Add a service');
    await t.enterText(find.widgetWithText(TextFormField, 'Name *'), 'Dental');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));
    expect(find.widgetWithText(TextFormField, 'Dental'), findsOneWidget, reason: 'Cancel keeps the form and its text');

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    await tap(t, find.widgetWithText(FilledButton, 'Discard'));
    expect(find.byType(AlertDialog), findsNothing);
    expect((await source.rows('services')).where((r) => r['name'] == 'Dental'), isEmpty);
  });

  testWidgets('Esc in an open dropdown closes only the menu, not the form', (t) async {
    await open(t, Routes.adminStations);
    await tapButton(t, 'Add a station');
    await t.tap(find.widgetWithText(DropdownMenuFormField<String>, 'Type *'));
    await t.pumpAndSettle();
    expect(find.text('Pharmacy'), findsWidgets);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Discard your changes?'), findsNothing);
  });

  testWidgets('Enter in a one-line field saves the form', (t) async {
    final source = await open(t, Routes.adminSettings);
    await t.tap(find.byTooltip('Edit Booking window'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'Days ahead *'), '60');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    final row = (await source.rows('system_settings')).firstWhere((r) => r['setting_key'] == 'booking_window_days');
    expect(row['setting_value'], 60);
  });

  testWidgets('a form keeps what was typed when the admin clicks beside it, and offers a time picker', (t) async {
    await open(t, Routes.adminSchedules);
    await tapButton(t, 'Add a schedule');
    await t.enterText(find.widgetWithText(TextFormField, 'Walk-ins a day *'), '25');
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, '25'), findsOneWidget);
    await t.tap(find.byTooltip('Pick a time: Starts at'));
    await t.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tapButton(t, 'OK');
    // The picked time is written the way the tables show it.
    expect(find.widgetWithText(TextFormField, '8:00 AM'), findsOneWidget);
    expect(find.text('Pick a time, or type it like 8:00 AM or 13:30'), findsWidgets);
    // A typed 24-hour time is read back in the same way.
    await t.enterText(find.widgetWithText(TextFormField, 'Ends at *'), '13:30');
    await t.pump();
    expect(find.text('1:30 PM. Pick a time, or type it like 8:00 AM or 13:30'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Effective from *'), '2026-12-25');
    await t.pump();
    expect(find.text('25 Dec 2026. Pick a date, or type it as YYYY-MM-DD'), findsOneWidget);
  });
}
