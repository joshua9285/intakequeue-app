import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/repositories/connection_watch.dart';

void main() {
  late DateTime now;
  late ConnectionWatch watch;

  setUp(() {
    now = DateTime(2026, 12, 3, 9);
    watch = ConnectionWatch(ping: () async {}, now: () => now);
  });

  test('not offline after a failure younger than 5 minutes', () {
    watch.failed();
    now = now.add(const Duration(minutes: 4, seconds: 59));
    watch.failed();
    expect(watch.offline, isFalse);
  });

  test('offline after 5 minutes of failures', () {
    var told = 0;
    watch.addListener(() => told++);
    watch.failed();
    now = now.add(const Duration(minutes: 5));
    watch.failed();
    watch.failed();
    expect(watch.offline, isTrue);
    expect(told, 1);
  });

  test('a success clears it', () {
    watch.failed();
    now = now.add(const Duration(minutes: 6));
    watch.failed();
    watch.succeeded();
    expect(watch.offline, isFalse);
    // The clock starts again from the next failure.
    watch.failed();
    expect(watch.offline, isFalse);
  });
}
