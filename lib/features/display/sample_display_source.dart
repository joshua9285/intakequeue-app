import 'dart:async';

import 'display_board.dart';

/// Made-up queue numbers so the display can be built and shown before the live data is connected.
/// Every few seconds each station calls its next number, so the screen moves like a real queue.
/// No names exist here at all; the display never has them.
class SampleDisplaySource implements DisplaySource {
  /// [tick] is how often the queue moves; null keeps it still (used in tests).
  const SampleDisplaySource({this.tick = const Duration(seconds: 8)});

  final Duration? tick;

  static const stations = [
    DisplayStation(stationId: 'ST1', name: 'Vital Signs'),
    DisplayStation(stationId: 'ST2', name: 'PhilHealth and Assessment'),
    DisplayStation(stationId: 'ST3', name: 'Consultation'),
    DisplayStation(stationId: 'ST4', name: 'Pharmacy'),
  ];

  @override
  bool get isSample => true;

  @override
  Stream<DisplaySnapshot> watch() {
    Timer? timer;
    var step = 0;
    late final StreamController<DisplaySnapshot> controller;
    controller = StreamController<DisplaySnapshot>(
      onListen: () {
        controller.add(snapshotAt(step));
        if (tick != null) timer = Timer.periodic(tick!, (_) => controller.add(snapshotAt(++step)));
      },
      onCancel: () => timer?.cancel(),
    );
    return controller.stream;
  }

  /// The RHU after [step] numbers have been called at each station. Built through
  /// [DisplaySnapshot.fromRows], the same path the live data will use.
  static DisplaySnapshot snapshotAt(int step) {
    String label(int n) => '${n % 3 == 0 ? 'B' : 'A'}-${n.toString().padLeft(3, '0')}';
    final now = DateTime.now().toIso8601String();
    final rows = <Map<String, dynamic>>[];
    for (final (i, s) in stations.indexed) {
      // Later stations are further behind: patients reach them after the earlier steps.
      final start = 30 - i * 6 + step;
      rows.addAll([
        for (var n = start - 2; n < start; n++)
          {'station_name': s.name, 'queue_label': label(n), 'status': 'in_service', 'sort_key': n},
        {'station_name': s.name, 'queue_label': label(start), 'status': 'called', 'called_at': now, 'sort_key': start},
        for (var n = start + 1; n <= start + 11 - i * 2; n++)
          {
            'station_name': s.name,
            'queue_label': label(n),
            'status': 'waiting',
            'is_priority': n % 5 == 0,
            // Same rule as the database: priority lane first, then by arrival.
            'sort_key': (n % 5 == 0 ? 0 : 100000) + n,
          },
      ]);
    }
    return DisplaySnapshot.fromRows(stations: stations, boardRows: rows);
  }
}
