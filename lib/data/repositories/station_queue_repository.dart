import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/station_queue.dart';
import 'station_queue_source.dart';

/// The real station queue, from Supabase (Fig. 10, 11). Reads tables under RLS and calls the
/// `public` wrapper functions for every action; the rules live in the database.
class SupabaseStationQueueSource implements StationQueueSource {
  SupabaseStationQueueSource(this._client);

  final SupabaseClient _client;
  RealtimeChannel? _channel;
  StreamController<void>? _changes;

  @override
  bool get isSample => false;

  /// Today's date at the RHU (Philippine time), as the database stores visit dates.
  static String _today() => DateTime.now().toUtc().add(const Duration(hours: 8)).toIso8601String().substring(0, 10);

  @override
  Future<List<QueueStation>> stations() async {
    final rows = await _client
        .from('stations')
        .select('station_id, name, step_order, servers, is_paused')
        .eq('is_active', true)
        .order('step_order');
    final entries = await _todaysOpenEntries();
    final pauses = await _client
        .from('station_pauses')
        .select('station_id, reason, paused_at')
        .isFilter('resumed_at', null);
    return [
      for (final r in rows)
        () {
          final id = r['station_id'] as String;
          final here = entries.where((e) => e['station_id'] == id).toList();
          final active = here.where((e) => e['status'] == 'called' || e['status'] == 'in_service').firstOrNull;
          final pause = pauses.where((p) => p['station_id'] == id).firstOrNull;
          return QueueStation(
            stationId: id,
            name: r['name'] as String,
            stepOrder: (r['step_order'] as num).toInt(),
            servers: (r['servers'] as num?)?.toInt() ?? 1,
            isPaused: r['is_paused'] == true,
            pauseReason: pause?['reason'] as String?,
            pausedAt: DateTime.tryParse('${pause?['paused_at']}')?.toLocal(),
            waitingCount: here.where((e) => e['status'] == 'waiting').length,
            nowServing: active == null ? null : _visit(active)['queue_label'] as String?,
          );
        }(),
    ];
  }

  @override
  Future<Set<String>?> myStationIds() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return <String>{};
    final profile = await _client.from('staff_profiles').select('role').eq('user_id', uid).maybeSingle();
    if (profile?['role'] != 'health_staff') return null;
    final rows = await _client
        .from('staff_station_assignments')
        .select('station_id')
        .eq('staff_id', uid)
        .isFilter('ended_at', null);
    return {for (final r in rows) r['station_id'] as String};
  }

  /// Open entries of today's active visits, with what the screen needs to show each one.
  Future<List<Map<String, dynamic>>> _todaysOpenEntries({String? stationId}) async {
    var query = _client
        .from('queue_entries')
        .select(
          'id, visit_id, station_id, status, line_at, queued_at, recall_count, '
          'visits!inner(queue_label, is_priority, visit_date, status, age_years, sex, '
          'initial_service:services!initial_service_id(name, queue_prefix), '
          'patients(first_name, last_name))',
        )
        .inFilter('status', ['waiting', 'called', 'in_service', 'skipped'])
        .eq('visits.visit_date', _today())
        .eq('visits.status', 'active');
    if (stationId != null) query = query.eq('station_id', stationId);
    return List<Map<String, dynamic>>.from(await query);
  }

  static Map<String, dynamic> _visit(Map<String, dynamic> entry) => Map<String, dynamic>.from(entry['visits'] as Map);

  @override
  Future<StationQueue> queue(String stationId) async {
    final station = (await stations()).firstWhere(
      (s) => s.stationId == stationId,
      orElse: () => throw const QueueActionException('This station does not exist.'),
    );
    final rows = await _todaysOpenEntries(stationId: stationId);
    final entries = [for (final r in rows) _entry(r)]..sort(_callOrder);

    final routeRows = await _client
        .from('service_stations')
        .select('service_id, step_order, services(name, queue_prefix)')
        .eq('station_id', stationId)
        .order('service_id');
    final services = [
      for (final r in routeRows)
        StationService(
          serviceId: r['service_id'] as String,
          letter: (r['services']?['queue_prefix'] as String?) ?? '',
          name: (r['services']?['name'] as String?) ?? r['service_id'] as String,
        ),
    ]..sort((a, b) => a.letter.compareTo(b.letter));

    int? limit;
    try {
      final s = await _client
          .from('system_settings')
          .select('setting_value')
          .eq('setting_key', 'recall_limit')
          .maybeSingle();
      limit = int.tryParse('${s?['setting_value']}');
    } on PostgrestException {
      limit = null; // not readable for this role; the database still enforces it
    }
    return StationQueue(station: station, entries: entries, services: services, recallLimit: limit);
  }

  QueueEntry _entry(Map<String, dynamic> r) {
    final v = _visit(r);
    final service = v['initial_service'] as Map?;
    final patient = v['patients'] as Map?;
    final name = [patient?['first_name'], patient?['last_name']].where((p) => p != null && '$p'.isNotEmpty).join(' ');
    final sex = v['sex'] as String?;
    final age = v['age_years'];
    return QueueEntry(
      entryId: (r['id'] as num).toInt(),
      visitId: (r['visit_id'] as num).toInt(),
      queueLabel: (v['queue_label'] as String?) ?? '—',
      status: r['status'] as String,
      serviceLetter: (service?['queue_prefix'] as String?) ?? '',
      serviceName: (service?['name'] as String?) ?? 'Service not set',
      isPriority: v['is_priority'] == true,
      patientName: name.isEmpty ? null : name,
      ageSex: [if (age != null) '$age y', ?sex].join(' · '),
      waitingSince: DateTime.tryParse('${r['queued_at']}')?.toLocal(),
      recallCount: (r['recall_count'] as num?)?.toInt() ?? 0,
      lineAt: DateTime.tryParse('${r['line_at']}'),
    );
  }

  /// Same order as the database: priority lane first, then place in line (waiting numbers),
  /// then the numbers being served, then skipped ones.
  static int _callOrder(QueueEntry a, QueueEntry b) {
    int rank(QueueEntry e) => switch (e.status) {
      'called' || 'in_service' => 0,
      'waiting' => e.isPriority ? 1 : 2,
      _ => 3,
    };
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final la = a.lineAt, lb = b.lineAt;
    if (la != null && lb != null) return la.compareTo(lb);
    return a.entryId.compareTo(b.entryId);
  }

  @override
  Stream<void> changes() {
    return (_changes ??= StreamController<void>.broadcast(
      onListen: () {
        // Queue rows, the paused flag (set on stations by a trigger) and priority (on visits).
        var channel = _client.channel('station-queue');
        for (final table in ['queue_entries', 'stations', 'visits']) {
          channel = channel.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => _changes?.add(null),
          );
        }
        _channel = channel.subscribe();
      },
      onCancel: () {
        final channel = _channel;
        if (channel != null) _client.removeChannel(channel);
        _channel = null;
      },
    )).stream;
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PostgrestException catch (e) {
      throw describe(e);
    } on Object catch (e) {
      throw QueueActionException.unexpected(e);
    }
  }

  /// The queue functions refuse in plain words ("This station is paused"); those are kept.
  /// Row level security, status races and duplicates come back as technical text; those are replaced.
  static QueueActionException describe(PostgrestException e) {
    final message = e.message;
    if (message.startsWith('Invalid queue status change')) {
      return const QueueActionException(QueueActionException.changed);
    }
    return switch (e.code) {
      // check_violation and raise exception: the functions' own sentences.
      '23514' || 'P0001' => QueueActionException(message),
      '42501' when message.startsWith('new row violates') || message.startsWith('permission denied') =>
        const QueueActionException(QueueActionException.notAllowed),
      '42501' => QueueActionException(message),
      '23505' => const QueueActionException(QueueActionException.duplicate),
      _ => const QueueActionException(QueueActionException.unknown),
    };
  }

  @override
  Future<bool> callNext(String stationId) => _run(() async {
    final rows = await _client.rpc('call_next_patient', params: {'p_station_id': stationId});
    return rows is List && rows.isNotEmpty;
  });

  @override
  Future<void> recall(int entryId) => _run(() => _client.rpc('recall_patient', params: {'p_entry_id': entryId}));

  @override
  Future<void> skip(int entryId) => _run(() => _client.rpc('skip_patient', params: {'p_entry_id': entryId}));

  @override
  Future<void> startService(int entryId) => _run(() => _client.rpc('start_service', params: {'p_entry_id': entryId}));

  @override
  Future<void> completeStep(int entryId) => _run(() => _client.rpc('complete_step', params: {'p_entry_id': entryId}));

  @override
  Future<void> putBack(int entryId, {required String reason}) => _run(
    () => _client.rpc(
      'requeue_patient',
      params: {'p_entry_id': entryId, 'p_original_position': true, 'p_reason': reason},
    ),
  );

  @override
  Future<void> transfer(int entryId, String toStationId, {required String reason}) => _run(
    () => _client.rpc(
      'transfer_patient',
      params: {'p_entry_id': entryId, 'p_to_station_id': toStationId, 'p_reason': reason},
    ),
  );

  @override
  Future<int> pause(String stationId, {required String reason, String? moveTo}) => _run(() async {
    try {
      await _client.from('station_pauses').insert({
        'station_id': stationId,
        'reason': reason,
        'takeover_station_id': ?moveTo,
      });
    } on PostgrestException catch (e) {
      // Only one open pause per station: someone else paused it first.
      if (e.code == '23505') throw const QueueActionException('This station is already paused.');
      rethrow;
    }
    if (moveTo == null) return 0;
    final moved = await _client.rpc(
      'move_waiting_patients',
      params: {'p_from_station_id': stationId, 'p_to_station_id': moveTo, 'p_reason': reason},
    );
    return (moved as num?)?.toInt() ?? 0;
  });

  @override
  Future<void> resume(String stationId) => _run(
    () => _client
        .from('station_pauses')
        // 'now' is read by Postgres as the server's time, so a slow device clock cannot break
        // the rule resumed_at >= paused_at.
        .update({'resumed_at': 'now'})
        .eq('station_id', stationId)
        .isFilter('resumed_at', null),
  );
}
