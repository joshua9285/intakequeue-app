// The fixes from the round 9 design review of the admin pages: each test is one finding.
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/app/shells/nav_tile.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
import 'package:intakequeue_app/features/admin/stations/station_skips.dart';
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

const _monday = 'More for General Consultation, Monday 8:00 AM';

/// Sample data where the first station insert fails, after the approval itself saved.
class _StationsFail extends SampleAdminSource {
  @override
  Future<void> insert(String table, DbRow values) async {
    if (table == 'staff_station_assignments') throw const AdminException('Sample failure: not saved.');
    return super.insert(table, values);
  }
}

void main() {
  group('P1: switching a station off', () {
    test('the path a new patient walks leaves out every station that is off', () {
      final stations = [
        for (final (id, name, on) in [('A', 'Vital Signs', true), ('B', 'Consultation', true), ('C', 'Pharmacy', false)])
          {'station_id': id, 'name': name, 'is_active': on},
      ];
      final steps = [
        for (final (i, id) in ['A', 'B', 'C'].indexed) {'service_id': 'S', 'station_id': id, 'step_order': i + 1},
      ];
      final services = [
        {'service_id': 'S', 'name': 'General', 'is_active': true},
      ];
      expect(walkedPath('S', steps: steps, stations: stations), 'Vital Signs, then Consultation');
      expect(routesWithout('B', services: services, steps: steps, stations: stations), ['General (Vital Signs)']);
      expect(routesWithout('Z', services: services, steps: steps, stations: stations), isEmpty);
    });

    testWidgets('asks first, naming the routes and that no doctor is seen; Go back keeps it on', (t) async {
      final source = await open(t, Routes.adminStations);
      await tap(t, find.byTooltip('Edit Consultation'));
      await tap(t, find.widgetWithText(CheckboxListTile, 'Active'));
      await tap(t, button('Save'));
      expect(find.text('Patients will skip this station'), findsOneWidget);
      expect(
        find.textContaining(
          'Their queue goes: General Consultation (Vital Signs, then Assessment, then Pharmacy); Prenatal Care',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('will not see a doctor or nurse for consultation'), findsOneWidget);
      await tap(t, find.widgetWithText(TextButton, 'Go back'));
      final st3 = (await source.rows('stations', equals: {'station_id': 'ST3'})).single;
      expect(st3['is_active'], isTrue);

      await tap(t, button('Save'));
      await tap(t, button('Save anyway'));
      expect(find.text('No: skipped in 3 routes'), findsOneWidget);
    });

    testWidgets('a station that is already off, or changes other than Active, save without asking', (t) async {
      await open(t, Routes.adminStations);
      await tap(t, find.byTooltip('Edit Pharmacy'));
      await t.enterText(field('Name *'), 'Pharmacy window');
      await tap(t, button('Save'));
      expect(find.text('Patients will skip this station'), findsNothing);
      expect(find.text('Changes saved.'), findsOneWidget);
    });

    testWidgets('the route table marks a station that is off as skipped, and says the path', (t) async {
      final source = SampleAdminSource();
      await source.update('stations', {'station_id': 'ST3'}, {'is_active': false});
      await open(t, Routes.adminServices, using: source);
      expect(find.text('Consultation (not active: skipped)'), findsOneWidget);
      expect(
        find.textContaining(
          'Consultation is not active, so new patients of General Consultation skip it and go: Vital Signs, then '
          'Assessment, then Pharmacy.',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('P3: usual minutes say which wins: a route step without its own shows the station\'s', (t) async {
    final source = SampleAdminSource();
    await source.update('stations', {'station_id': 'ST1'}, {'expected_service_minutes': 5});
    await source.update('service_stations', {'service_id': 'SV01', 'station_id': 'ST2'}, {'expected_minutes': 8});
    await open(t, Routes.adminServices, using: source);
    expect(find.text('5 (from Stations)'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
  });

  group('P3: Undo with a slot booked meanwhile', () {
    testWidgets('takes back every slot it can, keeps the booked one, and says so', (t) async {
      final source = await open(t, Routes.adminSchedules);
      await tap(t, find.byTooltip(_monday));
      await tap(t, find.text('Make slots'));
      await t.enterText(field('Minutes per slot *'), '60');
      await t.enterText(field('Online places per slot *'), '4');
      await tap(t, button('Make slots'));
      final made = [
        for (final s in await source.rows('schedule_slots'))
          if (s['id'] != 1 && s['id'] != 2) s,
      ];
      expect(made, hasLength(5));
      // A patient books the 11:00 slot before Undo is clicked.
      final booked = made.firstWhere((s) => s['starts_at'] == '11:00');
      await source.insert('appointments', {
        'id': 99,
        'patient_id': 1,
        'service_id': 'SV01',
        'slot_id': booked['id'],
        'appointment_date': '2030-01-07',
        'starts_at': '11:00:00',
        'status': 'booked',
        'needs_reschedule': false,
      });

      await tap(t, find.widgetWithText(TextButton, 'Undo'));
      final left = await source.rows('schedule_slots');
      expect(left, hasLength(3), reason: 'the 2 there before and the booked one');
      expect(left.any((s) => s['id'] == booked['id']), isTrue);
      expect(find.textContaining('Undone, except 1 slot that patients booked meanwhile'), findsOneWidget);
      expect(find.textContaining('11:00 AM'), findsWidgets);
      expect(find.widgetWithText(TextButton, 'Undo'), findsNothing, reason: 'nothing is left to undo');
    });

    testWidgets('Copy to days keeps a copy only while a booked slot of it stays', (t) async {
      final source = await open(t, Routes.adminSchedules);
      await tap(t, find.byTooltip(_monday));
      await tap(t, find.text('Copy to days'));
      await tap(t, find.widgetWithText(CheckboxListTile, 'Tuesday'));
      await tap(t, find.widgetWithText(CheckboxListTile, 'Wednesday'));
      await tap(t, button('Copy to 2 days'));
      final tuesday = (await source.rows('service_schedules', equals: {'weekday': 2})).single;
      final slot = (await source.rows('schedule_slots', equals: {'schedule_id': tuesday['id']})).first;
      await source.insert('appointments', {
        'id': 99,
        'patient_id': 1,
        'service_id': 'SV01',
        'slot_id': slot['id'],
        'appointment_date': '2030-01-08',
        'starts_at': '08:00:00',
        'status': 'booked',
        'needs_reschedule': false,
      });

      await tap(t, find.widgetWithText(TextButton, 'Undo'));
      expect(await source.rows('service_schedules', equals: {'weekday': 3}), isEmpty);
      expect(await source.rows('service_schedules', equals: {'weekday': 2}), hasLength(1));
      expect(await source.rows('schedule_slots', equals: {'schedule_id': tuesday['id']}), hasLength(1));
      expect(find.textContaining('Undone, except 1 slot'), findsOneWidget);
    });
  });

  testWidgets('P2: the confirm step counts settings too and links to each page', (t) async {
    await open(t, Routes.admin);
    expect(
      find.text('Still to confirm: 3 services, 4 stations, 3 priority groups, 5 settings.'),
      findsOneWidget,
    );
    for (final link in [
      'Services and routes: 3 services',
      'Stations: 4 stations',
      'Lists: 3 priority groups',
      'Settings: 5 settings',
    ]) {
      expect(find.widgetWithText(TextButton, link), findsOneWidget, reason: link);
    }
    await tap(t, find.widgetWithText(TextButton, 'Settings: 5 settings'));
    expect(GoRouter.of(t.element(find.byType(Scaffold).first)).state.uri.toString(), Routes.adminSettings);
  });

  group('P2: counts in the menu', () {
    testWidgets('pages with work waiting show how many, and the count follows an approval', (t) async {
      final semantics = t.ensureSemantics();
      await open(t, Routes.adminStaff);
      Finder count(String page, String n) =>
          find.descendant(of: find.widgetWithText(NavTile, page), matching: find.text(n));
      // One staff account waits; Records has one open duplicate pair and two privacy requests.
      expect(count('Staff accounts', '1'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'Staff accounts\s+1 waiting')), findsOneWidget);
      expect(find.bySemanticsLabel('Records, 3 waiting'), findsOneWidget, reason: 'the area adds its pages');

      await tap(t, button('Approve'));
      await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
      await tap(t, find.text('Front desk').last);
      await tap(t, button('Approve account'));
      expect(find.text('Waiting for approval (0)'), findsOneWidget);
      expect(count('Staff accounts', '1'), findsNothing, reason: 'no account waits now');
      semantics.dispose();
    });

    testWidgets('other roles see no counts', (t) async {
      t.view.physicalSize = const Size(1400, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        IntakeQueueApp(session: FakeSession(staffSession(StaffRole.desk)), admin: SampleAdminSource()),
      );
      await t.pumpAndSettle();
      GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.desk);
      await t.pumpAndSettle();
      expect(find.byType(NavTile), findsWidgets);
      for (final tile in t.widgetList<NavTile>(find.byType(NavTile))) {
        expect(tile.count, 0, reason: tile.item.label);
      }
    });
  });

  testWidgets('P2: Mark called takes a booking off Admin home, and stays listed on Schedules', (t) async {
    final source = await open(t, Routes.adminSchedules);
    expect(find.text('Bookings to reschedule (2)'), findsOneWidget);
    await tap(t, find.widgetWithText(OutlinedButton, 'Mark called'));
    expect(source.calls.single.$1, 'record_reschedule_call');
    expect(find.text('Bookings to reschedule (2, 1 not called yet)'), findsOneWidget);
    expect(find.textContaining('Called '), findsOneWidget);

    GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.admin);
    await t.pumpAndSettle();
    final item = find.widgetWithText(ListTile, 'Bookings to reschedule, patient not called yet');
    expect(find.descendant(of: item, matching: find.text('1')), findsOneWidget);
  });

  testWidgets('Bookings to reschedule: a child shows the guardian number, an adult the own number', (t) async {
    final source = SampleAdminSource();
    final marked = await source.rows('appointments', equals: const {'needs_reschedule': true, 'status': 'booked'});
    final child = marked.first['patient_id'];
    await source.update('patients', {'id': child}, {'guardian_contact_number': '09170000099'});
    await open(t, Routes.adminSchedules, using: source);
    expect(find.text('09170000099 (guardian)'), findsOneWidget);
    final others = await source.rows('patients', oneOf: ('id', [for (final b in marked) b['patient_id'] as Object]));
    final own = others.firstWhere((p) => p['id'] != child)['contact_number'];
    expect(find.text('$own'), findsWidgets, reason: 'a patient without a guardian number shows their own');
  });

  testWidgets('P3: an approval whose stations failed shows as approved after Cancel', (t) async {
    await open(t, Routes.adminStaff, using: _StationsFail());
    await tap(t, button('Approve'));
    await tap(t, find.byType(DropdownMenuFormField<StaffRole>));
    await tap(t, find.text('Health staff').last);
    await tap(t, find.widgetWithText(CheckboxListTile, 'Vital Signs'));
    await tap(t, button('Approve account'));
    expect(find.textContaining('is approved and can log in, but the stations were not saved'), findsOneWidget);
    await tap(t, find.widgetWithText(TextButton, 'Cancel'));
    expect(find.text('Waiting for approval (0)'), findsOneWidget);
    expect(find.textContaining('has no station yet. Use Stations below to add them.'), findsOneWidget);
  });

  testWidgets('P3: one word per action: Decline for staff accounts too, Delete for personal details', (t) async {
    await open(t, Routes.adminStaff);
    expect(find.widgetWithText(OutlinedButton, 'Decline'), findsOneWidget);
    expect(find.textContaining('Reject'), findsNothing);
    expect(find.text('Declined (1)'), findsOneWidget);

    GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.adminDataRequests);
    await t.pumpAndSettle();
    expect(find.text('Delete my data'), findsWidgets);
    expect(find.text('Delete personal details…'), findsOneWidget);
    expect(find.textContaining('Erase'), findsNothing);
  });

  testWidgets('P3: privacy requests waiting longest come first, with how long', (t) async {
    await open(t, Routes.adminDataRequests);
    final withdraw = t.getTopLeft(find.text('Withdraw consent').first).dy;
    final delete = t.getTopLeft(find.text('Delete my data').first).dy;
    expect(withdraw, lessThan(delete), reason: 'received 30 Nov, before the 1 Dec request');
    expect(find.textContaining(' · waiting '), findsNWidgets(2));
  });

  testWidgets('P3: the area words in the menu grow with the text size instead of shrinking back', (t) async {
    t.view.physicalSize = const Size(2400, 1600);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      IntakeQueueApp(session: FakeSession(staffSession(StaffRole.admin)), admin: SampleAdminSource()),
    );
    await t.pumpAndSettle();
    GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.adminStations);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    for (final word in ['Queue', 'Reports', 'Records', 'Admin']) {
      expect(find.ancestor(of: find.text(word), matching: find.byType(FittedBox)), findsNothing, reason: word);
      // The word is as wide as it is at this size: nothing squeezed it.
      final painter = TextPainter(
        text: TextSpan(text: word, style: t.widget<Text>(find.text(word).first).style),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(2),
      )..layout();
      expect(t.getSize(find.text(word).first).width, greaterThanOrEqualTo(painter.width - 0.5), reason: word);
      painter.dispose();
    }
  });
}
