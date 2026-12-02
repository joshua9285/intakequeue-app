/// What the public display shows, and where it gets it from (Fig. 15). Owner: Jane Arianne A. Gaela.
///
/// The display only ever sees queue numbers. Its data, all readable without login:
/// - `stations`: station_id, name, step_order, is_paused
/// - `queue_board` view (today only): queue_label, is_priority, station_name, status, called_at, sort_key.
///   No names, no patient IDs, no priority group.
/// - `service_disruptions`: public_message of the ones still open (ended_at is null)
library;

/// How many waiting numbers a station shows as "Next". The admin setting `display_next_count` lives in
/// `system_settings`, which only staff can read, so the display uses this fixed number for now.
const defaultNextCount = 6;

/// One station, from the `stations` table.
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

/// One station's numbers at one moment.
class DisplayBoard {
  const DisplayBoard({
    required this.stationId,
    required this.stationName,
    this.isPaused = false,
    this.calling = const [],
    this.inService = const [],
    this.next = const [],
    this.waitingCount = 0,
  });

  /// Builds one station's board from its `queue_board` rows.
  ///
  /// - calling: status 'called', most recently called first (the big number is `calling.first`)
  /// - inService: status 'in_service'
  /// - next: status 'waiting' in queue order (sort_key; the database already puts the priority lane first)
  factory DisplayBoard.fromRows({
    required DisplayStation station,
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
      stationId: station.stationId,
      stationName: station.name,
      isPaused: station.isPaused,
      calling: called.map(number).toList(),
      inService: rows.where((r) => r['status'] == 'in_service').map(number).toList(),
      next: waiting.take(nextCount).map(number).toList(),
      waitingCount: waiting.length,
    );
  }

  final String stationId;
  final String stationName;
  final bool isPaused;
  final List<BoardNumber> calling;
  final List<BoardNumber> inService;
  final List<BoardNumber> next;

  /// All waiting numbers, including those not shown in [next].
  final int waitingCount;
}

/// A disruption message for the waiting area. [stationId] null means the whole RHU.
class DisplayNotice {
  const DisplayNotice(this.message, {this.stationId});

  final String message;
  final String? stationId;
}

/// Everything the display shows at one moment: every station's board plus open notices.
class DisplaySnapshot {
  const DisplaySnapshot({required this.boards, this.notices = const []});

  /// Builds the snapshot from the three readable sources (see the top of this file).
  /// [stations] must already be in step order and active only.
  factory DisplaySnapshot.fromRows({
    required List<DisplayStation> stations,
    required List<Map<String, dynamic>> boardRows,
    List<Map<String, dynamic>> disruptionRows = const [],
    int nextCount = defaultNextCount,
  }) => DisplaySnapshot(
    boards: [
      for (final s in stations)
        DisplayBoard.fromRows(
          station: s,
          rows: boardRows.where((r) => r['station_name'] == s.name).toList(),
          nextCount: nextCount,
        ),
    ],
    notices: [
      for (final d in disruptionRows)
        if (d['ended_at'] == null) DisplayNotice(d['public_message'] as String, stationId: d['station_id'] as String?),
    ],
  );

  final List<DisplayBoard> boards;
  final List<DisplayNotice> notices;

  DisplayBoard? board(String stationId) => boards.where((b) => b.stationId == stationId).firstOrNull;

  /// Notices for one station's screen: its own plus those for the whole RHU.
  /// With no station, every notice (the all-stations board).
  List<String> noticesFor([String? stationId]) => [
    for (final n in notices)
      if (stationId == null || n.stationId == null || n.stationId == stationId) n.message,
  ];
}

/// Where the display gets its data. The live version (Supabase `stations`, `queue_board` and
/// `service_disruptions` with Realtime) belongs in lib/data/ (Daniel, roadmap D6) and is plugged in
/// with J10, building each value with [DisplaySnapshot.fromRows].
/// Until then the app uses SampleDisplaySource with made-up numbers.
abstract class DisplaySource {
  /// True when the numbers are made up. The display then says "Sample numbers".
  bool get isSample;

  /// A new snapshot whenever the queue, a station or a notice changes.
  /// An error on the stream means the connection dropped; the display shows "Reconnecting" with the
  /// time of the last update and keeps the last numbers until a new snapshot arrives.
  Stream<DisplaySnapshot> watch();
}
