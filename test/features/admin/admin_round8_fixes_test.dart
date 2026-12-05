// The fixes from the round 8 design review of the admin pages: each test is one finding.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
import 'package:intakequeue_app/features/admin/audit_log/audit_words.dart';
import 'package:intakequeue_app/features/admin/patients/patient_records_screen.dart';
import 'package:intakequeue_app/features/admin/widgets/record_editor.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

Future<SampleAdminSource> open(
  WidgetTester t,
  String route, {
  SampleAdminSource? using,
  Size size = const Size(1400, 1600),
}) async {
  t.view.physicalSize = size;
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
Finder field(String label) => find.widgetWithText(TextFormField, label);
String where(WidgetTester t) => GoRouter.of(t.element(find.byType(Scaffold).first)).state.uri.toString();

const _monday = 'More for General Consultation, Monday 8:00 AM';

/// Sample data where the four tables RHU Luisiana confirms are all confirmed.
class _AllConfirmed extends SampleAdminSource {
  @override
  Future<List<DbRow>> rows(
    String table, {
    List<String> orderBy = const [],
    bool descending = false,
    int? limit,
    DbRow equals = const {},
    (String, List<Object>)? oneOf,
    (List<String>, String)? search,
    (String, Object?, Object?)? between,
  }) async {
    final list = await super.rows(
      table,
      orderBy: orderBy,
      descending: descending,
      limit: limit,
      equals: equals,
      oneOf: oneOf,
      search: search,
      between: between,
    );
    const confirmed = {'services', 'stations', 'priority_groups', 'system_settings'};
    return confirmed.contains(table)
        ? [
            for (final r in list) {...r, 'status': 'confirmed'},
          ]
        : list;
  }
}

void main() {
  group('Make slots and Copy to days', () {
    testWidgets('Make slots says how many and when before saving, and Undo takes them back', (t) async {
      final source = await open(t, Routes.adminSchedules);
      await tap(t, find.byTooltip(_monday));
      await tap(t, find.text('Make slots'));
      await t.enterText(field('Minutes per slot *'), '60');
      await t.enterText(field('Online places per slot *'), '4');
      await t.pump();
      expect(
        find.text(
          'Makes 5 slots, 4 online places each, starting at 10:00 AM, 11:00 AM, 1:00 PM, 2:00 PM, 3:00 PM. '
          'Undo takes them back.',
        ),
        findsOneWidget,
      );
      await tap(t, button('Make slots'));
      expect(await source.rows('schedule_slots'), hasLength(7));
      expect(find.text('Made 5 slots.'), findsOneWidget);

      await tap(t, find.widgetWithText(TextButton, 'Undo'));
      expect(await source.rows('schedule_slots'), hasLength(2), reason: 'only the 5 made are taken back');
      expect(find.text('Made 5 slots.'), findsNothing);
    });

    testWidgets('Copy to days says what it adds, and Undo takes the copies and their slots back', (t) async {
      final source = await open(t, Routes.adminSchedules);
      await tap(t, find.byTooltip(_monday));
      await tap(t, find.text('Copy to days'));
      await tap(t, find.widgetWithText(CheckboxListTile, 'Tuesday'));
      await tap(t, find.widgetWithText(CheckboxListTile, 'Friday'));
      expect(
        find.text(
          'Adds 2 weekly schedules and 4 slots: General Consultation on Tuesday and Friday, 8:00 AM to 4:00 PM. '
          'Undo takes them back.',
        ),
        findsOneWidget,
      );
      await tap(t, button('Copy to 2 days'));
      expect(await source.rows('service_schedules'), hasLength(3));
      expect(await source.rows('schedule_slots'), hasLength(6));

      await tap(t, find.widgetWithText(TextButton, 'Undo'));
      expect(await source.rows('service_schedules'), hasLength(1));
      expect(await source.rows('schedule_slots'), hasLength(2));
    });

    testWidgets('a slot without bookings can be deleted; one with bookings says to untick Active', (t) async {
      final source = await open(t, Routes.adminSchedules);
      await tap(t, find.byTooltip('Delete the 9:00 AM to 10:00 AM slot'));
      await tap(t, find.widgetWithText(FilledButton, 'Delete'));
      expect(await source.rows('schedule_slots'), hasLength(1));

      await tap(t, find.byTooltip('Delete the 8:00 AM to 9:00 AM slot'));
      await tap(t, find.widgetWithText(FilledButton, 'Delete'));
      expect(
        find.text('Not deleted. It has bookings, so it cannot be deleted. Edit it and untick Active instead.'),
        findsOneWidget,
      );
      expect(await source.rows('schedule_slots'), hasLength(1));
    });

    testWidgets('a weekly schedule with booked slots is not deleted, nor are its slots', (t) async {
      final source = await open(t, Routes.adminSchedules);
      await tap(t, find.byTooltip('Delete General Consultation, Monday 8:00 AM'));
      expect(find.textContaining('Its slots are deleted with it'), findsOneWidget);
      await tap(t, find.widgetWithText(FilledButton, 'Delete'));
      expect(find.textContaining('It has bookings'), findsOneWidget);
      expect(await source.rows('service_schedules'), hasLength(1));
      expect(await source.rows('schedule_slots'), hasLength(2));
    });

    testWidgets('a long list of slots starts folded, and opens with one click', (t) async {
      await open(t, Routes.adminSchedules);
      await tap(t, find.byTooltip(_monday));
      await tap(t, find.text('Make slots'));
      await t.enterText(field('Minutes per slot *'), '10');
      await tap(t, button('Make slots'));
      // 8:00 to 4:00 every 10 minutes is 48, less lunch (6) and the two hours that have slots (12): 30, plus 2.
      expect(find.text('32 slots, folded to keep this page short.'), findsOneWidget);
      await tap(t, find.text('Show the 32 slots'));
      expect(find.text('Fold the slots'), findsOneWidget);
      expect(find.byTooltip('Edit the 3:50 PM to 4:00 PM slot'), findsOneWidget);
    });
  });

  group('Schedules page', () {
    testWidgets('jump links lead to each card; hours and holidays come before the slots', (t) async {
      await open(t, Routes.adminSchedules, size: const Size(1400, 800));
      double top(String title) => t.getTopLeft(find.text(title).last).dy;
      expect(top('RHU hours'), lessThan(top('Weekly schedules')));
      expect(top('Holidays and closures'), lessThan(top('Online time slots')));

      expect(top('Online time slots'), greaterThan(800), reason: 'out of view at first');
      await t.tap(find.widgetWithText(TextButton, 'Online time slots'));
      await t.pumpAndSettle();
      // The last card: the page scrolls to its end, with the card in view.
      expect(top('Online time slots'), inInclusiveRange(0, 700));
      await tap(t, find.widgetWithText(TextButton, 'RHU hours'));
      expect(top('RHU hours'), inInclusiveRange(0, 300));
    });

    testWidgets('a closed slot does not ask for online places', (t) async {
      await open(t, Routes.adminSchedules);
      await tap(t, find.widgetWithText(OutlinedButton, 'Close or change a slot'));
      expect(field('Online places on this date'), findsNothing);
      await tap(t, find.widgetWithText(CheckboxListTile, 'Slot stays open on this date'));
      expect(field('Online places on this date'), findsOneWidget);
    });
  });

  group('Patient records', () {
    testWidgets('a full name finds the patient, in either order', (t) async {
      await open(t, Routes.adminPatients);
      for (final (words, found) in [
        ('juan cruz', '2 found'),
        ('Cruz Juan', '2 found'),
        ('ana cruz', 'No patient found'),
      ]) {
        await t.enterText(find.widgetWithText(TextField, 'Name or patient number'), words);
        await tap(t, button('Search'));
        expect(find.text(found), findsOneWidget, reason: words);
      }
      expect(searchWords(' Sto. Tomas, (Zone 1) '), ['Sto', 'Tomas', 'Zone', '1']);
    });

    testWidgets('the picked patient is brought into view', (t) async {
      await open(t, Routes.adminPatients, size: const Size(1400, 600));
      await t.enterText(find.widgetWithText(TextField, 'Name or patient number'), 'r');
      await tap(t, button('Search'));
      await tap(t, find.text('Ana Reyes'));
      final correct = t.getTopLeft(find.text('Correct information')).dy;
      expect(correct, inInclusiveRange(0, 600));
    });

    testWidgets('a correction is checked as on the patient site', (t) async {
      final source = await open(t, '${Routes.adminPatients}?no=P-0001');
      // Juan Cruz is below 18 and has no guardian on record.
      await tap(t, button('Correct information'));
      await tap(t, button('Save'));
      expect(find.text('A patient below 18 needs a parent or guardian'), findsOneWidget);
      await t.enterText(field('Guardian (for minors)'), 'Maria Cruz');
      await t.enterText(field('Guardian contact number'), '12345');
      await tap(t, button('Save'));
      expect(find.text('Use 09XXXXXXXXX, +639XXXXXXXXX or a landline with its area code'), findsOneWidget);
      await t.enterText(field('Guardian contact number'), '0917 123-4567');
      await t.enterText(field('Birthdate *'), '2099-01-01');
      await tap(t, button('Save'));
      expect(find.text('Birthdate cannot be in the future'), findsOneWidget);
      await t.enterText(field('Birthdate *'), '2015-04-02');
      await tap(t, button('Save'));
      final juan = (await source.rows('patients', equals: {'id': 1})).single;
      expect((juan['guardian_name'], juan['guardian_contact_number']), ('Maria Cruz', '09171234567'));
    });

    test('the correction check takes a guardian marked missing, and an adult without one', () {
      final today = DateTime(2026, 12, 5);
      expect(checkPatientCorrection({'birthdate': '1990-01-01'}, today: today), isNull);
      expect(
        checkPatientCorrection({
          'birthdate': '2015-01-01',
          'missing_fields': {'guardian_name': true, 'guardian_contact_number': true},
        }, today: today),
        isNull,
      );
    });

    testWidgets('a long visit history says it stops at 30, and shows the rest on request', (t) async {
      final source = SampleAdminSource();
      await source.insertAll('visits', [
        for (var i = 1; i <= 35; i++)
          {
            'patient_id': 3,
            'initial_service_id': 'SV01',
            'visit_date': '2026-${(i % 11 + 1).toString().padLeft(2, '0')}-${(i % 27 + 1).toString().padLeft(2, '0')}',
            'status': 'completed',
          },
      ]);
      await open(t, '${Routes.adminPatients}?no=P-0003', using: source);
      expect(find.text('The latest 30 visits are shown.'), findsOneWidget);
      expect(find.textContaining(' · General Consultation · Completed'), findsNWidgets(30));
      await tap(t, find.widgetWithText(TextButton, 'Show all visits'));
      expect(find.textContaining(' · General Consultation · Completed'), findsNWidgets(35));
      expect(find.text('The latest 30 visits are shown.'), findsNothing);
    });

    testWidgets('a record opened from another page has Back to it, and the links open in the same tab', (t) async {
      await open(t, Routes.adminDuplicates);
      expect(find.byIcon(Icons.open_in_new), findsNothing);
      await tap(t, find.widgetWithText(TextButton, 'Open the full record of P-0002'));
      await tap(t, find.widgetWithText(TextButton, 'Back to Possible duplicates'));
      expect(where(t), Routes.adminDuplicates);

      await open(t, Routes.adminDataRequests);
      expect(find.byIcon(Icons.open_in_new), findsNothing);
    });
  });

  group('Audit log', () {
    test('the Schedules tables have names, and the filter is a short list of pages', () {
      expect(tableWords('calendar_exceptions'), 'Holiday or closure');
      expect(tableWords('rhu_hours'), 'RHU hours of a day');
      expect(tableWords('slot_overrides'), 'Change to a slot on one date');
      expect(tableWords('service_schedules'), 'Weekly schedule');
      expect(auditAreas.length, lessThanOrEqualTo(15));
      final schedules = auditAreas.firstWhere((a) => a.$1 == 'Schedules and slots').$2;
      expect(schedules, containsAll(['calendar_exceptions', 'rhu_hours', 'slot_overrides', 'schedule_slots']));
    });

    testWidgets('Where keeps the entries of one page', (t) async {
      await open(t, Routes.adminAuditLog);
      await tap(t, find.widgetWithText(DropdownMenuFormField<String?>, 'Where'));
      await tap(t, find.text('Settings').last);
      await tap(t, button('Apply'));
      expect(find.text('1 entry · Settings'), findsOneWidget);
    });
  });

  group('Services and saving', () {
    testWidgets('a queue letter another service has is caught in the form', (t) async {
      final source = await open(t, Routes.adminServices);
      await tap(t, find.widgetWithText(OutlinedButton, 'Add a service'));
      await t.enterText(field('Name *'), 'Dental');
      await t.enterText(field('Queue letter *'), 'A');
      await tap(t, button('Save'));
      expect(find.text('A is already the letter of General Consultation. Choose another one.'), findsOneWidget);
      expect(await source.rows('services'), hasLength(3));
    });

    test('the database rules an admin can meet have plain words', () {
      expect(
        explainWrite('23503', 'violates foreign key constraint "appointments_slot_id_fkey" on table "appointments"'),
        'It has bookings, so it cannot be deleted. Edit it and untick Active instead.',
      );
      expect(explainWrite('23505', 'violates unique constraint "services_queue_prefix_key"'), contains('queue letter'));
      expect(explainWrite('23514', 'violates check constraint "patients_contact_format"'), contains('09171234567'));
    });

    test('a phone number is saved without the spaces and dashes typed in it', () {
      expect(phoneDigits('0917 123-4567'), '09171234567');
    });
  });

  group('Admin home', () {
    testWidgets('a setup card lists the steps in order while something is left', (t) async {
      await open(t, Routes.admin);
      expect(find.text('Setting up'), findsOneWidget);
      expect(
        find.text('Done: Stations, Services and their routes, RHU hours, Weekly schedules, Online time slots.'),
        findsOneWidget,
      );
      expect(find.textContaining('Still to confirm'), findsOneWidget);
      // Patients can already book, so the daily list comes first.
      expect(t.getTopLeft(find.text('Needs attention')).dy, lessThan(t.getTopLeft(find.text('Setting up')).dy));
      // Duplicates and privacy requests say where they are in the menu.
      expect(find.text('Open to review. Under Records in the menu.'), findsWidgets);
    });

    testWidgets('a new RHU sees the first step to take', (t) async {
      await open(t, Routes.admin, using: SampleAdminSource(tables: {}));
      expect(find.text('No station yet. Add where patients wait.'), findsOneWidget);
      expect(find.text('No slot yet, so nobody can book online. Use Make slots on a schedule.'), findsOneWidget);
      // Nothing can be booked yet, so setting up comes first.
      expect(t.getTopLeft(find.text('Setting up')).dy, lessThan(t.getTopLeft(find.text('Needs attention')).dy));
    });

    testWidgets('the setup card goes away when everything is done', (t) async {
      await open(t, Routes.admin, using: _AllConfirmed());
      expect(find.text('Setting up'), findsNothing);
      expect(find.text('Needs attention'), findsOneWidget);
    });

    testWidgets('the page tiles of a row are the same height', (t) async {
      await open(t, Routes.admin, size: const Size(1000, 2400));
      double height(String page) => t.getSize(find.widgetWithText(OutlinedButton, page)).height;
      expect(height('Schedules and slots'), height('Lists'));
      expect(height('Patient records'), height('Data privacy requests'));
    });
  });
}
