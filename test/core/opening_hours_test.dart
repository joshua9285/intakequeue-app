import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/core/utils/opening_hours.dart';
import 'package:intakequeue_app/data/repositories/help_source.dart';

void main() {
  // Monday to Friday 8:00 to 17:00 with lunch 12:00 to 13:00; closed on weekends.
  final week = [
    for (var d = 1; d <= 7; d++)
      OpeningDay(
        weekday: d,
        isOpen: d <= 5,
        opensAt: d <= 5 ? '08:00:00' : null,
        closesAt: d <= 5 ? '17:00:00' : null,
        lunchStart: d <= 5 ? '12:00:00' : null,
        lunchEnd: d <= 5 ? '13:00:00' : null,
      ),
  ];
  // 2026-12-07 is a Monday.
  DateTime at(int day, int hour, [int minute = 0]) => DateTime(2026, 12, day, hour, minute);

  test('open hours, lunch included, are not "closed"', () {
    expect(closedUntil(week, at(7, 8)), isNull);
    expect(closedUntil(week, at(7, 12, 30)), isNull);
    expect(closedUntil(week, at(7, 16, 59)), isNull);
  });

  test('early in the morning it opens today', () {
    final next = closedUntil(week, at(7, 6, 30))!;
    expect((next.daysFromNow, next.weekday, next.opensAt), (0, 1, '08:00:00'));
  });

  test('in the evening it opens tomorrow', () {
    final next = closedUntil(week, at(7, 17))!;
    expect((next.daysFromNow, next.weekday), (1, 2));
  });

  test('on Friday evening and over the weekend it opens on Monday', () {
    expect(closedUntil(week, at(11, 18))!.daysFromNow, 3);
    expect(closedUntil(week, at(12, 10))!.daysFromNow, 2);
    expect(closedUntil(week, at(13, 10))!.weekday, 1);
  });

  test('unknown hours never say closed', () {
    expect(closedUntil(const [], at(7, 22)), isNull);
    expect(closedUntil([for (var d = 1; d <= 7; d++) OpeningDay(weekday: d, isOpen: false)], at(7, 22)), isNull);
  });
}
