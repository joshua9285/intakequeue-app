import 'dart:async';

import 'display_board.dart';

/// Made-up queue numbers so the display can be built and shown before the live data is connected.
/// Every few seconds the next number is called, so the screen moves like a real queue.
/// No names exist here at all; the display never has them.
class SampleDisplaySource implements DisplaySource {
  /// [tick] is how often the queue moves; null keeps it still (used in tests).
  const SampleDisplaySource({this.tick = const Duration(seconds: 8)});

  final Duration? tick;

  static const _stations = [
    DisplayStation(stationId: 'ST1', name: 'Vital Signs'),
    DisplayStation(stationId: 'ST2', name: 'PhilHealth and Assessment'),
    DisplayStation(stationId: 'ST3', name: 'Consultation'),
    DisplayStation(stationId: 'ST4', name: 'Pharmacy'),
  ];

  @override
  bool get isSample => true;

  @override
  Future<List<DisplayStation>> stations() async => _stations;

  @override
  Stream<DisplayBoard> watch(String stationId) {
    Timer? timer;
    var step = 0;
    late final StreamController<DisplayBoard> controller;
    controller = StreamController<DisplayBoard>(
      onListen: () {
        controller.add(boardAt(stationId, step));
        if (tick != null) timer = Timer.periodic(tick!, (_) => controller.add(boardAt(stationId, ++step)));
      },
      onCancel: () => timer?.cancel(),
    );
    return controller.stream;
  }

  /// The board after [step] numbers have been called. Built through [DisplayBoard.fromRows],
  /// the same path the live data will use.
  static DisplayBoard boardAt(String stationId, int step) {
    final station = _stations.firstWhere(
      (s) => s.stationId == stationId,
      orElse: () => DisplayStation(stationId: stationId, name: stationId),
    );
    final start = 10 + _stations.indexOf(station) * 7 + step; // number now being called
    String label(int n) => '${n % 3 == 0 ? 'B' : 'A'}-${n.toString().padLeft(3, '0')}';
    final now = DateTime.now();

    final rows = <Map<String, dynamic>>[
      for (var n = start - 2; n < start; n++) {'queue_label': label(n), 'status': 'in_service', 'sort_key': n},
      {'queue_label': label(start), 'status': 'called', 'called_at': now.toIso8601String(), 'sort_key': start},
      for (var n = start + 1; n <= start + 11; n++)
        {
          'queue_label': label(n),
          'status': 'waiting',
          'is_priority': n % 5 == 0,
          // Same rule as the database: priority lane first, then by arrival.
          'sort_key': (n % 5 == 0 ? 0 : 100000) + n,
        },
    ];
    return DisplayBoard.fromRows(stationName: station.name, isPaused: station.isPaused, rows: rows);
  }
}
