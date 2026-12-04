import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/desk.dart' show IssuedNumber;
import '../models/patient_portal.dart' show BookingCatalog, rhuToday;
import '../models/queue_fix.dart';
import 'queue_fix_source.dart';
import 'run_action.dart';

/// The real Exceptions and Corrections data, from Supabase. Reads tables under RLS (health staff
/// see the visits at their own stations) and calls the `public` wrapper functions.
class SupabaseQueueFixSource implements QueueFixSource {
  SupabaseQueueFixSource(this._client);

  final SupabaseClient _client;
  RealtimeChannel? _channel;
  StreamController<void>? _changes;

  static String get _today => BookingCatalog.dateKey(rhuToday());

  @override
  bool get isSample => false;

  @override
  Stream<void> changes() {
    return (_changes ??= StreamController<void>.broadcast(
      onListen: () {
        var channel = _client.channel('queue-fixes');
        for (final table in ['visits', 'queue_entries', 'service_disruptions']) {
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

  @override
  Future<TodayVisit?> findVisit(String queueLabel, {DateTime? date}) => runAction(() async {
    final label = queueLabel.trim().toUpperCase();
    if (label.isEmpty) return null;
    final row = await _client
        .from('visits')
        .select(TodayVisit.columns)
        .eq('queue_label', label)
        .eq('visit_date', date == null ? _today : BookingCatalog.dateKey(date))
        .maybeSingle();
    return row == null ? null : TodayVisit.fromRow(row);
  });

  Future<void> _close(int visitId, String status, String reason) => runAction(
    () => _client.rpc('close_visit', params: {'p_visit_id': visitId, 'p_status': status, 'p_reason': reason.trim()}),
  );

  @override
  Future<void> markLeft(int visitId, String reason) => _close(visitId, 'left', reason);

  @override
  Future<void> finishEmergency(int visitId, String reason) => _close(visitId, 'completed', reason);

  @override
  Future<List<TodayVisit>> openEmergencies() => runAction(() async {
    final rows = await _client
        .from('visits')
        .select(TodayVisit.columns)
        .eq('visit_date', _today)
        .eq('is_emergency', true)
        .eq('status', 'active')
        .order('arrived_at', ascending: true);
    return [for (final r in rows) TodayVisit.fromRow(r)];
  });

  @override
  Future<IssuedNumber> recordEmergency({
    required int patientId,
    required String serviceId,
    String? stationId,
    int? expectedMinutes,
  }) => runAction(() async {
    final visit = await _client.rpc(
      'record_emergency',
      params: {
        'p_patient_id': patientId,
        'p_service_id': serviceId,
        'p_station_id': stationId,
        'p_expected_minutes': expectedMinutes,
      },
    ) as Map<String, dynamic>;
    return IssuedNumber(
      visitId: (visit['id'] as num).toInt(),
      queueLabel: visit['queue_label'] as String?,
      isPriority: true,
    );
  });

  @override
  Future<List<Disruption>> openDisruptions() => runAction(() async {
    final rows = await _client
        .from('service_disruptions')
        .select(Disruption.columns)
        .isFilter('ended_at', null)
        // One of an earlier day is over: the database closes it at the next check.
        .gte('starts_at', '${_today}T00:00:00+08:00')
        .neq('kind', 'emergency')
        .order('starts_at', ascending: true);
    return [for (final r in rows) Disruption.fromRow(r)];
  });

  @override
  Future<void> startDisruption({
    required String kind,
    required String message,
    String? stationId,
    required bool stopCalls,
    int? expectedMinutes,
  }) => runAction(
    () => _client.rpc(
      'start_disruption',
      params: {
        'p_kind': kind,
        'p_public_message': message.trim(),
        'p_station_id': stationId,
        'p_expected_minutes': expectedMinutes,
        'p_blocks_calls': stopCalls,
      },
    ),
  );

  @override
  Future<void> changeEstimate(int id, int minutes) =>
      runAction(() => _client.rpc('update_disruption', params: {'p_id': id, 'p_expected_minutes': minutes}));

  @override
  Future<void> endDisruption(int id) => runAction(() => _client.rpc('update_disruption', params: {'p_id': id}));

  @override
  Future<List<QueueEvent>> history(int visitId) => runAction(() async {
    final rows = await _client
        .from('queue_events')
        .select(
          'occurred_at, event_type, from_status, to_status, reason, actor_user_id, '
          'entry:queue_entries!inner(visit_id, station:stations(name))',
        )
        .eq('entry.visit_id', visitId)
        .order('occurred_at', ascending: false);
    final actors = {for (final r in rows) ?r['actor_user_id'] as String?};
    final names = <String, String>{};
    if (actors.isNotEmpty) {
      final staff = await _client.from('staff_profiles').select('user_id, full_name').inFilter('user_id', [...actors]);
      for (final s in staff) {
        names[s['user_id'] as String] = s['full_name'] as String? ?? '';
      }
    }
    return [
      for (final r in rows)
        QueueEvent(
          at: DateTime.parse('${r['occurred_at']}').toLocal(),
          type: '${r['event_type']}',
          fromStatus: r['from_status'] as String?,
          toStatus: '${r['to_status']}',
          reason: r['reason'] as String?,
          actorName: names[r['actor_user_id']],
          stationName: ((r['entry'] as Map?)?['station'] as Map?)?['name'] as String?,
        ),
    ];
  });

  @override
  Future<void> putBack(int entryId, String reason) => runAction(
    () => _client.rpc(
      'requeue_patient',
      params: {'p_entry_id': entryId, 'p_original_position': true, 'p_reason': reason.trim()},
    ),
  );

  @override
  Future<void> reopen(int entryId, String reason) =>
      runAction(() => _client.rpc('reopen_step', params: {'p_entry_id': entryId, 'p_reason': reason.trim()}));
}
