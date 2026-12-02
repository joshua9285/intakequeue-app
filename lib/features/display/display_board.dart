/// What the public display shows, and where it gets it from (Fig. 15). Owner: Jane Arianne A. Gaela.
///
/// The display only ever sees queue numbers. The rows come from the `queue_board` view, which has
/// no names, no patient IDs and no priority group: queue_label, is_priority, station_name, status,
/// called_at, is_paused, sort_key.
library;

/// How many waiting numbers the "Next" column shows. The admin setting `display_next_count` lives in
/// `system_settings`, which only staff can read, so the display uses this fixed number for now.
const defaultNextCount = 6;

/// One station the display can show, from the `stations` table (readable without login).
class DisplayStation {
  const DisplayStation({required this.stationId, required this.name, this.isPaused = false});

  final String stationId;
  final String name;
  final bool isPaused;
}

/// One number on the board.
class BoardNumber {
  const BoardNumber(this.label, {this.isPriority = false});

  final String label;
  final bool isPriority;
}

/// Everything one station's display shows at one moment.
class DisplayBoard {
  const DisplayBoard({
    required this.stationName,
    this.isPaused = false,
    this.calling = const [],
    this.inService = const [],
    this.next = const [],
    this.waitingCount = 0,
  });

  /// Builds the board from `queue_board` rows of ONE station (today only; the view filters the date).
  ///
  /// - calling: status 'called', most recently called first (the big number is `calling.first`)
  /// - inService: status 'in_service'
  /// - next: status 'waiting' in queue order (sort_key; priority lane already sorts first)
  factory DisplayBoard.fromRows({
    required String stationName,
    required bool isPaused,
    required List<Map<String, dynamic>> rows,
    int nextCount = defaultNextCount,
  }) {
    BoardNumber number(Map<String, dynamic> r) =>
        BoardNumber(r['queue_label'] as String, isPriority: r['is_priority'] == true);
    DateTime calledAt(Map<String, dynamic> r) =>
        DateTime.tryParse('${r['called_at']}') ?? DateTime.fromMillisecondsSinceEpoch(0);

    final called = rows.where((r) => r['status'] == 'called').toList()
      ..sort((a, b) => calledAt(b).compareTo(calledAt(a)));
    final waiting = rows.where((r) => r['status'] == 'waiting').toList()
      ..sort((a, b) => (a['sort_key'] as num).compareTo(b['sort_key'] as num));

    return DisplayBoard(
      stationName: stationName,
      isPaused: isPaused,
      calling: called.map(number).toList(),
      inService: rows.where((r) => r['status'] == 'in_service').map(number).toList(),
      next: waiting.take(nextCount).map(number).toList(),
      waitingCount: waiting.length,
    );
  }

  final String stationName;
  final bool isPaused;
  final List<BoardNumber> calling;
  final List<BoardNumber> inService;
  final List<BoardNumber> next;

  /// All waiting numbers, including those not shown in [next].
  final int waitingCount;
}

/// Where the display gets its data. The live version (Supabase `stations` + `queue_board` with
/// Realtime) belongs in lib/data/ (Daniel, roadmap D6) and is plugged in with J10.
/// Until then the app uses [SampleDisplaySource] with made-up numbers.
abstract class DisplaySource {
  /// True when the numbers are made up. The display then says "Sample numbers".
  bool get isSample;

  /// Active stations, in step order.
  Future<List<DisplayStation>> stations();

  /// The board for one station: a new value whenever the queue changes.
  /// An error on the stream means the connection dropped; the display shows "Offline"
  /// and keeps the last numbers until a new value arrives.
  Stream<DisplayBoard> watch(String stationId);
}
