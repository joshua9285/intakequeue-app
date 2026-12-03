import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/my_queue.dart';

/// Written by Jane for J6; Daniel reviews.
///
/// Where the patient's "My queue" page gets its data (Fig. 5). Same idea as the display's source:
/// the page only talks to this interface. [SupabaseMyQueueSource] is the real one;
/// `SampleMyQueueSource` makes up numbers so the page can be shown before the RHU has visits.
abstract class MyQueueSource {
  /// True while the numbers are made up. The page then says "Sample numbers".
  bool get isSample;

  /// The latest picture now, again whenever something changes, and every 30 seconds as a fallback.
  /// An error means the connection dropped: the page keeps the last picture and says Reconnecting.
  Stream<MyQueueSnapshot> watch();
}

/// Reads the signed-in patient's own visits, bookings and family members from Supabase.
/// RLS only returns rows the patient owns, so no other patient can ever appear here.
class SupabaseMyQueueSource implements MyQueueSource {
  SupabaseMyQueueSource(this._client, {this.refreshEvery = const Duration(seconds: 30)});

  final SupabaseClient _client;
  final Duration refreshEvery;

  @override
  bool get isSample => false;

  /// Today's date at the RHU (Philippine time), as the database stores visit dates.
  static String _today() => DateTime.now().toUtc().add(const Duration(hours: 8)).toIso8601String().substring(0, 10);

  @override
  Stream<MyQueueSnapshot> watch() {
    Timer? timer;
    Timer? debounce;
    RealtimeChannel? channel;
    var loading = false, again = false;
    late final StreamController<MyQueueSnapshot> controller;

    Future<void> refresh() async {
      // One read at a time; a change that arrives meanwhile triggers one more read.
      if (loading) {
        again = true;
        return;
      }
      loading = true;
      try {
        final snapshot = await load();
        if (!controller.isClosed) controller.add(snapshot);
      } on Object catch (e) {
        if (!controller.isClosed) controller.addError(e);
      } finally {
        loading = false;
        if (again) {
          again = false;
          unawaited(refresh());
        }
      }
    }

    void onChange() {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 400), refresh);
    }

    controller = StreamController<MyQueueSnapshot>(
      onListen: () {
        unawaited(refresh());
        timer = Timer.periodic(refreshEvery, (_) => refresh());
        // Any change to these tables can change the card. RLS limits what each patient hears about.
        var c = _client.channel('my-queue');
        for (final table in const ['queue_entries', 'visits', 'appointments', 'stations', 'service_disruptions']) {
          c = c.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => onChange(),
          );
        }
        channel = c.subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.channelError || status == RealtimeSubscribeStatus.timedOut) {
            if (!controller.isClosed) controller.addError(error ?? 'Realtime connection lost');
          } else if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(refresh());
          }
        });
      },
      onCancel: () {
        timer?.cancel();
        debounce?.cancel();
        final c = channel;
        if (c != null) _client.removeChannel(c);
      },
    );
    return controller.stream;
  }

  /// One full read: who is in the account, their visits today, where each stands.
  Future<MyQueueSnapshot> load() async {
    final today = _today();
    List<Map<String, dynamic>> rows(Object? data) => List<Map<String, dynamic>>.from(data as List);

    final patients = rows(
      await _client.from('patients').select('id, first_name, relationship_to_holder').isFilter('archived_at', null),
    );
    final status = rows(await _client.from('my_queue_status').select());
    final estimates = rows(await _client.rpc('my_queue_estimates'));
    final visits = rows(
      await _client
          .from('visits')
          .select('id, is_priority, initial_service:services!initial_service_id(name)')
          .eq('visit_date', today),
    );
    final visitIds = [for (final v in visits) v['id']];
    final steps = visitIds.isEmpty
        ? <Map<String, dynamic>>[]
        : rows(
            await _client
                .from('queue_entries')
                .select('visit_id, station_id, step_order, status')
                .inFilter('visit_id', visitIds),
          );
    final appointments = rows(
      await _client
          .from('appointments')
          .select('reference_no, patient_id, queue_label, service_id, service:services(name)')
          .eq('appointment_date', today)
          .eq('status', 'booked'),
    );
    final stations = rows(await _client.from('stations').select('station_id, name'));

    // The route of a booked service, for patients who have no visit yet.
    final routes = <String, List<String>>{};
    final serviceIds = {for (final a in appointments) a['service_id'] as String};
    if (serviceIds.isNotEmpty) {
      final route = rows(
        await _client
            .from('service_stations')
            .select('service_id, station_id, step_order')
            .inFilter('service_id', serviceIds.toList())
            .order('step_order', ascending: true),
      );
      for (final r in route) {
        routes.putIfAbsent(r['service_id'] as String, () => []).add(r['station_id'] as String);
      }
    }

    return MyQueueSnapshot.fromRows(
      patients: patients,
      status: status,
      estimates: estimates,
      visits: visits,
      steps: steps,
      appointments: appointments,
      stationNames: {for (final s in stations) s['station_id'] as String: s['name'] as String},
      serviceRoutes: routes,
    );
  }
}
