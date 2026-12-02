import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/features/display/display_board.dart';

void main() {
  const consult = DisplayStation(stationId: 'ST3', name: 'Consultation');
  const pharmacy = DisplayStation(stationId: 'ST4', name: 'Pharmacy', isPaused: true);

  Map<String, dynamic> row(
    String label,
    String status, {
    String station = 'Consultation',
    num sort = 0,
    bool priority = false,
    String? calledAt,
  }) => {
    'station_name': station,
    'queue_label': label,
    'status': status,
    'sort_key': sort,
    'is_priority': priority,
    'called_at': calledAt,
  };

  DisplayBoard build(List<Map<String, dynamic>> rows, {int nextCount = defaultNextCount}) =>
      DisplayBoard.fromRows(station: consult, rows: rows, nextCount: nextCount);

  test('the most recently called number is the big one', () {
    final board = build([
      row('A-010', 'called', calledAt: '2026-12-02T08:00:00+08:00'),
      row('A-012', 'called', calledAt: '2026-12-02T08:05:00+08:00'),
      row('A-009', 'in_service'),
    ]);
    expect(board.calling.map((n) => n.label), ['A-012', 'A-010']);
    expect(board.inService.map((n) => n.label), ['A-009']);
  });

  test('next follows the queue order from sort_key (priority lane sorts first in the database)', () {
    final board = build([
      row('A-015', 'waiting', sort: 100015),
      row('A-020', 'waiting', sort: 20, priority: true),
      row('A-014', 'waiting', sort: 100014),
    ]);
    expect(board.next.map((n) => n.label), ['A-020', 'A-014', 'A-015']);
    expect(board.next.first.isPriority, isTrue);
  });

  test('shows only the first few waiting numbers but counts all of them', () {
    final board = build([for (var i = 1; i <= 9; i++) row('A-00$i', 'waiting', sort: i)], nextCount: 4);
    expect(board.next.length, 4);
    expect(board.waitingCount, 9);
  });

  test('the snapshot splits the board rows by station, in step order', () {
    final snap = DisplaySnapshot.fromRows(
      stations: const [consult, pharmacy],
      boardRows: [
        row('A-012', 'called'),
        row('B-003', 'called', station: 'Pharmacy'),
      ],
    );
    expect(snap.boards.map((b) => b.stationId), ['ST3', 'ST4']);
    expect(snap.board('ST3')!.calling.single.label, 'A-012');
    expect(snap.board('ST4')!.calling.single.label, 'B-003');
    expect(snap.board('ST4')!.isPaused, isTrue);
    expect(snap.board('ST9'), isNull);
  });

  test('only open disruptions are shown, and a station sees its own plus RHU-wide ones', () {
    final snap = DisplaySnapshot.fromRows(
      stations: const [consult, pharmacy],
      boardRows: const [],
      disruptionRows: [
        {'public_message': 'Power interruption. Please wait.', 'station_id': null, 'ended_at': null},
        {'public_message': 'Pharmacy on break until 1:00 PM.', 'station_id': 'ST4', 'ended_at': null},
        {'public_message': 'Old notice', 'station_id': null, 'ended_at': '2026-12-02T07:00:00+08:00'},
      ],
    );
    expect(snap.noticesFor(), ['Power interruption. Please wait.', 'Pharmacy on break until 1:00 PM.']);
    expect(snap.noticesFor('ST3'), ['Power interruption. Please wait.']);
    expect(snap.noticesFor('ST4'), hasLength(2));
  });
}
