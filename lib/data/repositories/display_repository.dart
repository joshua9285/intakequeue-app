import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/display/display_board.dart';
import '../models/patient_portal.dart' show BookingCatalog, rhuToday;

/// The real public display data, from Supabase (Fig. 15). Nobody is logged in on the waiting-room TV, so
/// everything here is readable by the `anon` role and carries no names:
/// - `stations` (name, paused flag, step order)
/// - the `queue_board` view (queue label, priority lane, status, called time; today only)
/// - `service_disruptions`: only the open ones, and only the public message columns
///
/// Live updates: Realtime tells us when the board or a station changes, then the three sources are read again.
/// Notices (disruptions) are not listened to, because Realtime cannot follow a table whose columns are limited
/// for anon, so every [refreshEvery] the display reads again anyway. That is also the safety net if the
/// Realtime connection drops silently.
class SupabaseDisplaySource implements DisplaySource {
  SupabaseDisplaySource(
    SupabaseClient client, {
    Duration refreshEvery = const Duration(seconds: 30),
    Duration debounce = const Duration(milliseconds: 300),
  }) : this.custom(
         load: () => _readAll(client),
         listen: (onChange) => _subscribeTo(client, onChange),
         refreshEvery: refreshEvery,
         debounce: debounce,
       );

  /// For tests: [load] builds a snapshot, [listen] reports changes and returns the function that stops listening.
  SupabaseDisplaySource.custom({
    required this.load,
    required this.listen,
    this.refreshEvery = const Duration(seconds: 30),
    this.debounce = const Duration(milliseconds: 300),
  });

  final Future<DisplaySnapshot> Function() load;
  final void Function() Function(void Function() onChange) listen;
  final Duration refreshEvery;
  final Duration debounce;

  @override
  bool get isSample => false;

  @override
  Stream<DisplaySnapshot> watch() {
    late final StreamController<DisplaySnapshot> controller;
    Timer? refresh, wait;
    void Function()? stopListening;
    var reading = false;
    var readAgain = false;
    var closed = false;

    Future<void> read() async {
      // One read at a time; a change that arrives meanwhile triggers one more read afterwards.
      if (closed) return;
      if (reading) {
        readAgain = true;
        return;
      }
      reading = true;
      try {
        final snapshot = await load();
        if (!controller.isClosed) controller.add(snapshot);
      } catch (e) {
        // The display keeps its last numbers and says "Reconnecting" until a read works again.
        if (!controller.isClosed) controller.addError(e);
      } finally {
        reading = false;
        if (readAgain && !controller.isClosed) {
          readAgain = false;
          unawaited(read());
        }
      }
    }

    void changed() {
      if (closed) return; // an event that was already on its way when the display closed
      wait?.cancel();
      wait = Timer(debounce, read);
    }

    controller = StreamController<DisplaySnapshot>(
      onListen: () {
        unawaited(read());
        stopListening = listen(changed);
        refresh = Timer.periodic(refreshEvery, (_) => unawaited(read()));
      },
      onCancel: () {
        closed = true;
        wait?.cancel();
        refresh?.cancel();
        stopListening?.call();
      },
    );
    return controller.stream;
  }

  static Future<DisplaySnapshot> _readAll(SupabaseClient client) async {
    final results = await Future.wait([
      client
          .from('stations')
          .select('station_id, name, is_paused')
          .eq('is_active', true)
          .order('step_order', ascending: true),
      client.from('queue_board').select('queue_label, is_priority, station_name, status, called_at, sort_key'),
      client
          .from('service_disruptions')
          .select('station_id, public_message, ended_at')
          .isFilter('ended_at', null)
          .gte('starts_at', '${BookingCatalog.dateKey(rhuToday())}T00:00:00+08:00'),
    ]);
    List<Map<String, dynamic>> rows(int i) => List<Map<String, dynamic>>.from(results[i]);
    return DisplaySnapshot.fromRows(
      stations: [
        for (final s in rows(0))
          DisplayStation(
            stationId: s['station_id'] as String,
            name: s['name'] as String,
            isPaused: s['is_paused'] == true,
          ),
      ],
      boardRows: rows(1),
      // A disruption without a public message has nothing to show on the TV.
      disruptionRows: [
        for (final d in rows(2))
          if (d['public_message'] != null) d,
      ],
    );
  }

  static void Function() _subscribeTo(SupabaseClient client, void Function() onChange) {
    var channel = client.channel('public-display');
    for (final table in ['public_queue_board', 'stations']) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => onChange(),
      );
    }
    // After a dropped connection comes back, read again: events during the gap were missed.
    channel.subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) onChange();
    });
    return () => client.removeChannel(channel);
  }
}
