import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/features/display/display_board.dart';

void main() {
  Map<String, dynamic> row(String label, String status, {num sort = 0, bool priority = false, String? calledAt}) => {
    'queue_label': label,
    'status': status,
    'sort_key': sort,
    'is_priority': priority,
    'called_at': calledAt,
  };

  DisplayBoard build(List<Map<String, dynamic>> rows, {int nextCount = defaultNextCount}) =>
      DisplayBoard.fromRows(stationName: 'Consultation', isPaused: false, rows: rows, nextCount: nextCount);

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

  test('an empty queue gives an empty board', () {
    final board = build([]);
    expect(board.calling, isEmpty);
    expect(board.next, isEmpty);
    expect(board.waitingCount, 0);
  });
}
