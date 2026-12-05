import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intakequeue_app/app/app.dart';
import 'package:intakequeue_app/app/routes.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';
import 'package:intakequeue_app/data/repositories/admin_repository.dart';
import 'package:intakequeue_app/data/repositories/sample_admin_source.dart';
import 'package:intakequeue_app/features/admin/home/today_glance.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_session.dart';

/// Sample data where the queue cannot be read, as when the connection drops.
class _QueueFails extends SampleAdminSource {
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
  }) {
    if (table == 'queue_entries') throw const AdminException('This could not be loaded.');
    return super.rows(
      table,
      orderBy: orderBy,
      descending: descending,
      limit: limit,
      equals: equals,
      oneOf: oneOf,
      search: search,
      between: between,
    );
  }
}

Future<SampleAdminSource> _open(WidgetTester t, {SampleAdminSource? using}) async {
  t.view.physicalSize = const Size(1400, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final source = using ?? SampleAdminSource();
  await t.pumpWidget(
    IntakeQueueApp(key: UniqueKey(), session: FakeSession(staffSession(StaffRole.admin)), admin: source),
  );
  await t.pumpAndSettle();
  GoRouter.of(t.element(find.byType(Scaffold).first)).go(Routes.admin);
  await t.pumpAndSettle();
  return source;
}

/// The box of one figure, when it shows [value].
Finder _figure(String label, String value) =>
    find.descendant(of: find.byKey(ValueKey('glance:$label')), matching: find.text(value));

void main() {
  final now = DateTime.utc(2026, 12, 5, 4, 0); // 12:00 noon in the Philippines

  DbRow queue(String status, int minutesAgo) => {
    'status': status,
    'original_queued_at': now.subtract(Duration(minutes: minutesAgo)).toIso8601String(),
  };

  group('TodayGlance.of', () {
    test('counts who waits, who is served, who finished, and how long the longest wait is', () {
      final g = TodayGlance.of(
        queue: [queue('waiting', 12), queue('waiting', 41), queue('called', 5), queue('in_service', 20)],
        visits: [
          {'status': 'completed'},
          {'status': 'completed'},
          {'status': 'active'},
          {'status': 'cancelled'},
        ],
        stations: const [],
        now: now,
      );
      expect((g.waiting, g.beingServed), (2, 2));
      expect(g.longestWaitMinutes, 41);
      expect((g.finished, g.arrived), (2, 3), reason: 'a cancelled visit never arrived');
    });

    test('nobody waiting means no longest wait, not zero', () {
      final g = TodayGlance.of(queue: [queue('in_service', 3)], visits: const [], stations: const [], now: now);
      expect((g.waiting, g.longestWaitMinutes), (0, null));
    });

    test('a clock a little behind never gives a negative wait', () {
      final g = TodayGlance.of(queue: [queue('waiting', -3)], visits: const [], stations: const [], now: now);
      expect(g.longestWaitMinutes, 0);
    });

    test('names the paused stations that are in use', () {
      final g = TodayGlance.of(
        queue: const [],
        visits: const [],
        stations: [
          {'name': 'Pharmacy', 'is_paused': true, 'is_active': true},
          {'name': 'Old room', 'is_paused': true, 'is_active': false},
          {'name': 'Consultation', 'is_paused': false, 'is_active': true},
        ],
        now: now,
      );
      expect(g.pausedStations, ['Pharmacy']);
    });
  });

  group('the Philippine day', () {
    test('is the day in Manila, not in UTC', () {
      expect(rhuDayKeys(DateTime.utc(2026, 12, 5, 15, 59)), ('2026-12-05', '2026-12-06'), reason: '11:59 PM in Manila');
      expect(rhuDayKeys(DateTime.utc(2026, 12, 5, 16, 0)), ('2026-12-06', '2026-12-07'), reason: 'midnight in Manila');
    });

    test('rolls over a month and a year', () {
      expect(rhuDayKeys(DateTime.utc(2026, 12, 31, 20, 0)), ('2027-01-01', '2027-01-02'));
    });
  });

  test('loadTodayGlance reads the three tables and works the figures out', () async {
    final g = await loadTodayGlance(SampleAdminSource());
    expect((g.waiting, g.beingServed), (2, 1));
    expect((g.finished, g.arrived), (1, 3));
    expect(g.longestWaitMinutes, isNotNull);
    expect(g.pausedStations, isEmpty);
  });

  group('Admin home', () {
    testWidgets('shows the queue at a glance above what needs attention', (t) async {
      await _open(t);
      expect(find.text('Today at a glance'), findsOneWidget);
      expect(_figure('Waiting now', '2'), findsOneWidget);
      expect(_figure('Being served', '1'), findsOneWidget);
      expect(_figure('Finished today', '1 of 3'), findsOneWidget);
      expect(find.textContaining(' min'), findsWidgets, reason: 'the longest wait');
      expect(find.text('No station is paused.'), findsOneWidget);
      final glance = t.getTopLeft(find.text('Today at a glance')).dy;
      expect(glance, lessThan(t.getTopLeft(find.text('Needs attention')).dy));
    });

    testWidgets('a screen reader hears each figure as one sentence', (t) async {
      final semantics = t.ensureSemantics();
      await _open(t);
      expect(find.bySemanticsLabel(RegExp(r'Waiting now:\s*2')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'Finished today:\s*1 of 3')), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a paused station is named and leads to Stations', (t) async {
      final source = SampleAdminSource();
      await source.update('stations', {'station_id': 'ST4'}, {'is_paused': true});
      await _open(t, using: source);
      expect(find.text('Paused: Pharmacy'), findsOneWidget);
      await t.tap(find.text('Paused: Pharmacy'));
      await t.pumpAndSettle();
      expect(GoRouter.of(t.element(find.byType(Scaffold).first)).state.uri.toString(), Routes.adminStations);
    });

    testWidgets('if the queue cannot be read, the page still works and says so', (t) async {
      await _open(t, using: _QueueFails());
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.text('Needs attention'), findsOneWidget);
    });

    testWidgets('Refresh reads the queue again', (t) async {
      final source = SampleAdminSource();
      await _open(t, using: source);
      expect(_figure('Waiting now', '2'), findsOneWidget);
      await source.update('queue_entries', {'id': 202}, {'status': 'called'});
      await t.tap(find.widgetWithText(TextButton, 'Refresh'));
      await t.pumpAndSettle();
      expect(_figure('Waiting now', '1'), findsOneWidget);
      expect(_figure('Being served', '2'), findsOneWidget);
    });
  });
}
