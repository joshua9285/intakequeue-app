import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/repositories/display_repository.dart';
import 'package:intakequeue_app/features/display/display_board.dart';

/// A fake database for the display: [calls] counts reads, [fail] makes the next reads fail, [change] acts like
/// a Realtime event, [listening] says whether the display is still subscribed.
class _Fake {
  int calls = 0;
  bool fail = false;
  bool listening = false;
  void Function()? _onChange;

  Future<DisplaySnapshot> load() async {
    calls++;
    if (fail) throw StateError('offline');
    return DisplaySnapshot.fromRows(
      stations: const [DisplayStation(stationId: 'ST1', name: 'Vital Signs')],
      boardRows: [
        {'station_name': 'Vital Signs', 'queue_label': 'A-0$calls', 'status': 'called', 'sort_key': calls},
      ],
    );
  }

  void Function() listen(void Function() onChange) {
    listening = true;
    _onChange = onChange;
    return () => listening = false;
  }

  void change() => _onChange?.call();

  SupabaseDisplaySource source({Duration refresh = const Duration(seconds: 30)}) => SupabaseDisplaySource.custom(
    load: load,
    listen: listen,
    refreshEvery: refresh,
    debounce: const Duration(milliseconds: 20),
  );
}

Future<void> pause([int ms = 80]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('says it is live data, not sample numbers', () {
    expect(_Fake().source().isSample, isFalse);
  });

  test('reads at once when someone starts watching, and listens for changes', () async {
    final fake = _Fake();
    final snapshots = <DisplaySnapshot>[];
    final sub = fake.source().watch().listen(snapshots.add);
    await pause();
    expect(snapshots, hasLength(1));
    expect(snapshots.single.boards.single.calling.single.label, 'A-01');
    expect(fake.listening, isTrue);
    await sub.cancel();
  });

  test('a change reads again, and a burst of changes reads once', () async {
    final fake = _Fake();
    final labels = <String>[];
    final sub = fake.source().watch().listen((s) => labels.add(s.boards.single.calling.single.label));
    await pause();
    fake
      ..change()
      ..change()
      ..change();
    await pause();
    expect(fake.calls, 2);
    expect(labels, ['A-01', 'A-02']);
    await sub.cancel();
  });

  test('a failed read reaches the display as an error, and the next good read recovers', () async {
    final fake = _Fake()..fail = true;
    final snapshots = <DisplaySnapshot>[];
    final errors = <Object>[];
    final sub = fake
        .source(refresh: const Duration(milliseconds: 60))
        .watch()
        .listen(snapshots.add, onError: errors.add);
    await pause(30);
    expect(errors, isNotEmpty);
    expect(snapshots, isEmpty);
    fake.fail = false;
    await pause(150);
    expect(snapshots, isNotEmpty);
    await sub.cancel();
  });

  test('reads again by itself every so often, even if no change arrives', () async {
    final fake = _Fake();
    final sub = fake.source(refresh: const Duration(milliseconds: 40)).watch().listen((_) {});
    await pause(170);
    expect(fake.calls, greaterThanOrEqualTo(3));
    await sub.cancel();
  });

  test('stops listening and reading when the display closes', () async {
    final fake = _Fake();
    final sub = fake.source(refresh: const Duration(milliseconds: 40)).watch().listen((_) {});
    await pause();
    await sub.cancel();
    final after = fake.calls;
    fake.change();
    await pause(150);
    expect(fake.listening, isFalse);
    expect(fake.calls, after);
  });
}
