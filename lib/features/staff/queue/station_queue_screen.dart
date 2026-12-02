import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/session.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/station_queue_source.dart';

/// Station queue (Fig. 10, 11): one station's live queue, with every station one tap away.
///
/// Stations (where patients wait) and services (what they came for) are kept apart on screen:
/// the picker is by station, each number carries its service, and the waiting list can be
/// filtered by service. The queue number stays the same as a patient moves from station to station.
class StationQueueScreen extends StatefulWidget {
  const StationQueueScreen({super.key, required this.source, this.stationId});

  final StationQueueSource source;

  /// From the address. Null or unknown opens the first station this person works at.
  final String? stationId;

  @override
  State<StationQueueScreen> createState() => _StationQueueScreenState();
}

class _StationQueueScreenState extends State<StationQueueScreen> {
  List<QueueStation>? _stations;
  Set<String>? _mine;
  StationQueue? _queue;
  String? _error;
  bool _busy = false;
  String? _serviceFilter;
  StreamSubscription<void>? _sub;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.source.changes().listen((_) => _load());
    // Waiting times move even when nothing changes.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  bool _canAct(String stationId) {
    final role = SessionScope.of(context).snapshot.role;
    if (role == StaffRole.healthWorker) return _mine == null || _mine!.contains(stationId);
    return true;
  }

  /// `move_waiting_patients` is for the front desk and admin only.
  bool get _canMoveWaiting => SessionScope.of(context).snapshot.role != StaffRole.healthWorker;

  String? _pick(List<QueueStation> stations) {
    if (stations.isEmpty) return null;
    final wanted = stations.where((s) => s.stationId == widget.stationId).firstOrNull;
    return (wanted ?? stations.where((s) => _canAct(s.stationId)).firstOrNull ?? stations.first).stationId;
  }

  Future<void> _load() async {
    try {
      final stations = await widget.source.stations();
      final mine = await widget.source.myStationIds();
      if (!mounted) return;
      _mine = mine;
      final id = _pick(stations);
      final queue = id == null ? null : await widget.source.queue(id);
      if (!mounted) return;
      setState(() {
        _stations = stations;
        _queue = queue;
        _error = null;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  /// Runs one action, then reloads. A refusal from the database is shown, never swallowed,
  /// and any other error is shown in plain words.
  Future<void> _act(Future<Object?> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (done != null && mounted) _toast(done);
    } on Object catch (e) {
      if (mounted) _toast(QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<bool> _confirm(String title, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  /// Asks for a reason, and optionally a station: required with [stations] (transfer),
  /// optional with [moveTo] (pause). Null when cancelled.
  Future<({String reason, String? station})?> _askReason(
    String title, {
    required String yes,
    List<QueueStation>? stations,
    List<QueueStation>? moveTo,
    String? note,
    String? reasonHint,
  }) async {
    final form = GlobalKey<FormState>();
    final reason = TextEditingController();
    String? station;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (note != null) ...[Text(note), const SizedBox(height: 16)],
                if (stations != null) ...[
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: 'To station'),
                    items: [
                      for (final s in stations)
                        DropdownMenuItem(value: s.stationId, child: Text('${s.stepOrder}. ${s.name}')),
                    ],
                    onChanged: (v) => station = v,
                    validator: (v) => v == null ? 'Choose the station' : null,
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: reason,
                  autofocus: true,
                  decoration: InputDecoration(labelText: 'Reason', hintText: reasonHint),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'A reason is required' : null,
                ),
                if (moveTo != null) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Waiting patients'),
                    items: [
                      const DropdownMenuItem(child: Text('Keep them here')),
                      for (final s in moveTo)
                        DropdownMenuItem(value: s.stationId, child: Text('Move them to ${s.stepOrder}. ${s.name}')),
                    ],
                    onChanged: (v) => station = v,
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(c, true);
            },
            child: Text(yes),
          ),
        ],
      ),
    );
    if (ok != true) return null;
    return (reason: reason.text.trim(), station: station);
  }

  Future<void> _pause(StationQueue queue, List<QueueStation> stations) async {
    final name = queue.station.name;
    final r = await _askReason(
      'Pause $name',
      yes: 'Pause station',
      note: 'Calling stops here. Waiting patients keep their place, and the display shows Paused.',
      reasonHint: 'For example: staff on break',
      moveTo: _canMoveWaiting && queue.waiting.isNotEmpty
          ? [
              for (final s in stations)
                if (s.stationId != queue.station.stationId) s,
            ]
          : null,
    );
    if (r == null) return;
    final to = stations.where((s) => s.stationId == r.station).firstOrNull;
    await _act(() async {
      final moved = await widget.source.pause(queue.station.stationId, reason: r.reason, moveTo: r.station);
      if (mounted) {
        _toast(
          to == null
              ? '$name is paused'
              : '$name is paused. $moved waiting ${moved == 1 ? 'patient' : 'patients'} moved to ${to.name}.',
        );
      }
      return moved;
    });
  }

  Future<void> _resume(StationQueue queue) async {
    final name = queue.station.name;
    if (await _confirm('Resume $name?', 'Resume station')) {
      await _act(() => widget.source.resume(queue.station.stationId), done: '$name is open again');
    }
  }

  @override
  Widget build(BuildContext context) {
    final stations = _stations;
    final queue = _queue;
    final text = Theme.of(context).textTheme;
    if (_error != null && queue == null) {
      return _Centered(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load the queue',
        message: _error!,
        action: FilledButton(onPressed: _load, child: const Text('Try again')),
      );
    }
    if (stations == null || queue == null) {
      return stations != null && stations.isEmpty
          ? const _Centered(
              icon: Icons.meeting_room_outlined,
              title: 'No stations are set up yet',
              message: 'An admin adds stations under Admin > Stations.',
            )
          : const Center(child: CircularProgressIndicator());
    }
    final canAct = _canAct(queue.station.stationId);
    final filter = queue.services.any((s) => s.letter == _serviceFilter) ? _serviceFilter : null;
    final scheme = Theme.of(context).colorScheme;
    // Same top band and side space as the landing page.
    final band = scheme.brightness == Brightness.dark ? Palette.night : Palette.line;
    final gutter = MediaQuery.sizeOf(context).width >= 700 ? 24.0 : 20.0;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: band,
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Semantics(header: true, child: Text('Station queues', style: text.headlineLarge)),
                      _LiveChip(sample: widget.source.isSample, reconnecting: _error != null),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'A station is where a patient waits. A service is what they came for. '
                    'The queue number (its letter is the service) stays the same from station to station.',
                    style: text.bodyLarge,
                  ),
                  const SizedBox(height: 20),
                  _StationPicker(
                    stations: stations,
                    selectedId: queue.station.stationId,
                    canAct: _canAct,
                    onPick: (id) => context.go(Routes.station(id)),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StationHeader(
                  queue: queue,
                  stationCount: stations.length,
                  action: canAct && !queue.station.isPaused
                      ? OutlinedButton.icon(
                          onPressed: _busy ? null : () => _pause(queue, stations),
                          icon: const Icon(Icons.pause_circle_outline),
                          label: const Text('Pause station'),
                        )
                      : null,
                ),
                if (queue.station.isPaused)
                  _PausedBanner(station: queue.station, onResume: canAct && !_busy ? () => _resume(queue) : null),
                if (!canAct)
                  const _Banner(
                    icon: Icons.visibility_outlined,
                    text: 'View only. You are not assigned to this station, so you cannot call or change numbers here.',
                  ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, size) {
                    final left = _NowServing(
                      queue: queue,
                      canAct: canAct && !_busy,
                      onCallNext: () => _act(() async {
                        final called = await widget.source.callNext(queue.station.stationId);
                        if (!called && mounted) _toast('No one is waiting.');
                        return called;
                      }),
                      onStart: (e) =>
                          _act(() => widget.source.startService(e.entryId), done: '${e.queueLabel}: service started'),
                      onRecall: (e) => _act(
                        () => widget.source.recall(e.entryId),
                        done: '${e.queueLabel} shown again on the display',
                      ),
                      onSkip: (e) async {
                        if (await _confirm('Skip ${e.queueLabel}?', 'Skip')) {
                          await _act(() => widget.source.skip(e.entryId), done: '${e.queueLabel} skipped');
                        }
                      },
                      onComplete: (e) =>
                          _act(() => widget.source.completeStep(e.entryId), done: '${e.queueLabel}: step completed'),
                      onTransfer: (e) async {
                        final others = stations.where((s) => s.stationId != queue.station.stationId).toList();
                        final r = await _askReason(
                          'Transfer ${e.queueLabel} to the correct station',
                          yes: 'Transfer',
                          stations: others,
                        );
                        if (r != null) {
                          await _act(
                            () => widget.source.transfer(e.entryId, r.station!, reason: r.reason),
                            done: '${e.queueLabel} transferred with the same queue number',
                          );
                        }
                      },
                      onOpenRecord: (e) => context.go(Routes.stationVisit(queue.station.stationId, '${e.visitId}')),
                    );
                    final right = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _WaitingList(
                          queue: queue,
                          filter: filter,
                          onFilter: (letter) => setState(() => _serviceFilter = letter),
                        ),
                        const SizedBox(height: 16),
                        _SkippedList(
                          entries: queue.skipped,
                          canAct: canAct && !_busy,
                          onPutBack: (e) async {
                            final r = await _askReason('Put ${e.queueLabel} back in the queue', yes: 'Put back');
                            if (r != null) {
                              await _act(
                                () => widget.source.putBack(e.entryId, reason: r.reason),
                                done: '${e.queueLabel} is back in its original place',
                              );
                            }
                          },
                        ),
                      ],
                    );
                    return size.maxWidth >= 900
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 5, child: left),
                              const SizedBox(width: 16),
                              Expanded(flex: 6, child: right),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [left, const SizedBox(height: 16), right],
                          );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ pieces

class _LiveChip extends StatelessWidget {
  const _LiveChip({required this.sample, required this.reconnecting});

  final bool sample;
  final bool reconnecting;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final color = reconnecting ? c.skipped : (sample ? c.called : c.inService);
    final label = reconnecting ? 'Reconnecting' : (sample ? 'Sample numbers' : 'Live');
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 10, color: color),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Every station at once: step number, name, how many wait, and who is being served.
class _StationPicker extends StatelessWidget {
  const _StationPicker({required this.stations, required this.selectedId, required this.canAct, required this.onPick});

  final List<QueueStation> stations;
  final String selectedId;
  final bool Function(String stationId) canAct;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    return LayoutBuilder(
      builder: (context, size) {
        final columns = size.maxWidth >= 900 ? stations.length : (size.maxWidth >= 480 ? 2 : 1);
        final gap = 12.0;
        final width = (size.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final s in stations)
              SizedBox(
                width: width,
                child: Semantics(
                  button: true,
                  selected: s.stationId == selectedId,
                  label: 'Station ${s.stepOrder}, ${s.name}, ${s.waitingCount} waiting',
                  child: Material(
                    color: s.stationId == selectedId ? scheme.primaryContainer : scheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: s.stationId == selectedId ? scheme.primary : scheme.outlineVariant,
                        width: s.stationId == selectedId ? 2 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => onPick(s.stationId),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 124),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: scheme.primary,
                                    foregroundColor: scheme.onPrimary,
                                    child: Text('${s.stepOrder}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      s.name,
                                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                                      maxLines: 2,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '${s.waitingCount} waiting',
                                style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                s.nowServing == null ? 'No one called' : 'Serving ${s.nowServing}',
                                style: text.bodyMedium?.copyWith(
                                  color: s.nowServing == null ? scheme.onSurfaceVariant : c.inService,
                                ),
                              ),
                              if (s.isPaused || !canAct(s.stationId)) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    if (s.isPaused) _Tag('Paused', c.called),
                                    if (!canAct(s.stationId)) _Tag('View only', scheme.outline),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StationHeader extends StatelessWidget {
  const _StationHeader({required this.queue, required this.stationCount, this.action});

  final StationQueue queue;
  final int stationCount;

  /// Pause station, when this person may pause it.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Step ${queue.station.stepOrder} of $stationCount · ${queue.station.name}',
                style: text.headlineMedium,
              ),
            ),
            ?action,
          ],
        ),
        if (queue.services.isNotEmpty)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: Text(
                '${queue.services.length} services pass through this station',
                style: text.bodyMedium?.copyWith(color: scheme.secondary, fontWeight: FontWeight.w700),
              ),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              expandedAlignment: Alignment.centerLeft,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final s in queue.services) _ServiceChip(s.letter, s.name)],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The station is paused: why, since when, and Resume.
class _PausedBanner extends StatelessWidget {
  const _PausedBanner({required this.station, required this.onResume});

  final QueueStation station;
  final VoidCallback? onResume;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final amber = Theme.of(context).extension<QueueStatusColors>()!.called;
    final since = station.pausedAt == null ? 'Paused' : 'Paused since ${Fmt.time(station.pausedAt!)}';
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(
          color: amber.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: amber),
        ),
        child: LayoutBuilder(
          builder: (context, size) {
            final words = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Icon(Icons.pause_circle_outline, color: amber)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [since, ?station.pauseReason].join(' · '),
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const Text('Calling is off. Waiting patients keep their place, and the display shows Paused.'),
                    ],
                  ),
                ),
              ],
            );
            final resume = onResume == null
                ? null
                : FilledButton.icon(
                    onPressed: onResume,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Resume station'),
                  );
            // Button beside the words when there is room, under them on a phone.
            if (size.maxWidth >= 640) {
              return Row(
                children: [
                  Expanded(child: words),
                  if (resume != null) ...[const SizedBox(width: 16), resume],
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                words,
                if (resume != null) ...[const SizedBox(height: 12), resume],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The patients being called or served, each on the staff "door" panel of the landing page,
/// then Call next while the station has room ([QueueStation.servers]).
class _NowServing extends StatelessWidget {
  const _NowServing({
    required this.queue,
    required this.canAct,
    required this.onCallNext,
    required this.onStart,
    required this.onRecall,
    required this.onSkip,
    required this.onComplete,
    required this.onTransfer,
    required this.onOpenRecord,
  });

  final StationQueue queue;
  final bool canAct;
  final VoidCallback onCallNext;
  final ValueChanged<QueueEntry> onStart, onRecall, onSkip, onComplete, onTransfer, onOpenRecord;

  @override
  Widget build(BuildContext context) {
    final active = queue.active;
    final waiting = queue.waiting;
    final next = waiting.firstOrNull;
    // Why Call next is off, if it is. The database does not stop a second call, so the screen does.
    final String? blocked = !canAct
        ? null
        : queue.station.isPaused
        ? 'Calling is off while the station is paused.'
        : next == null
        ? null
        : !queue.hasRoom
        ? (active.length == 1
              ? 'Finish or skip ${active.first.queueLabel} before calling the next number.'
              : 'Finish or skip a current number before calling the next one.')
        : null;
    final call = FilledButton.icon(
      onPressed: canAct && blocked == null && next != null ? onCallNext : null,
      icon: const Icon(Icons.campaign_outlined),
      label: Text(next == null ? 'No one is waiting' : 'Call next'),
    );
    final nextLine = next == null
        ? 'No one is waiting at this station.'
        : 'Next in line: ${next.queueLabel} · ${next.serviceName}';

    if (active.isEmpty) {
      return _Door(
        child: Builder(
          builder: (context) {
            final text = Theme.of(context).textTheme;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Now serving', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('No one yet', style: text.displaySmall),
                const SizedBox(height: 8),
                Text(nextLine, style: text.bodyLarge),
                const SizedBox(height: 20),
                Align(alignment: Alignment.centerLeft, child: call),
                if (blocked != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(blocked)),
              ],
            );
          },
        ),
      );
    }

    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in active) ...[_current(e), const SizedBox(height: 12)],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 10,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nextLine, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                    if (blocked != null) Text(blocked, style: text.bodyMedium),
                  ],
                ),
                call,
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// One number being called or served, with the actions its status allows.
  Widget _current(QueueEntry e) => _Door(child: Builder(builder: (context) => _currentBody(context, e)));

  Widget _currentBody(BuildContext context, QueueEntry e) {
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final calling = e.status == 'called';
    final color = c.forStatus(e.status);
    final limit = queue.recallLimit;
    final atLimit = limit != null && e.recallCount >= limit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  ExcludeSemantics(child: Icon(Icons.circle, size: 12, color: color)),
                  const SizedBox(width: 8),
                  Text(
                    calling ? 'Now calling' : 'In service',
                    style: text.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
            if (e.isPriority) _Tag('Priority', c.priority),
          ],
        ),
        const SizedBox(height: 4),
        Text(e.queueLabel, style: text.displayMedium?.copyWith(height: 1.1)),
        const SizedBox(height: 8),
        _ServiceChip(e.serviceLetter, e.serviceName),
        const SizedBox(height: 12),
        Text(
          [e.patientName ?? 'Name not available', if (e.ageSex != null && e.ageSex!.isNotEmpty) e.ageSex!].join(' · '),
          style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text('Check the number and name privately. Never call out the name.', style: text.bodySmall),
        const SizedBox(height: 16),
        if (calling)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: canAct ? () => onStart(e) : null,
                child: const Text('Patient is here: start service'),
              ),
              OutlinedButton(
                onPressed: canAct && !atLimit ? () => onRecall(e) : null,
                child: Text(limit == null ? 'Recall (${e.recallCount})' : 'Recall (${e.recallCount} of $limit)'),
              ),
              OutlinedButton(onPressed: canAct ? () => onSkip(e) : null, child: const Text('Skip')),
              TextButton(onPressed: canAct ? () => onTransfer(e) : null, child: const Text('Wrong station: transfer')),
            ],
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(onPressed: canAct ? () => onComplete(e) : null, child: const Text('Complete this step')),
              OutlinedButton(onPressed: () => onOpenRecord(e), child: const Text('Open service record')),
              TextButton(onPressed: canAct ? () => onTransfer(e) : null, child: const Text('Wrong station: transfer')),
            ],
          ),
        if (calling && atLimit)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Recall limit reached. Skip this number; it can be put back later.',
              style: text.bodySmall?.copyWith(color: c.skipped),
            ),
          ),
      ],
    );
  }
}

/// The staff door of the landing page: an ink panel (with a sky edge in dark mode) whose
/// contents use the dark theme, so buttons are sky with night text, as on the landing page.
class _Door extends StatelessWidget {
  const _Door({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Theme(
      data: AppTheme.dark,
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 22),
        decoration: BoxDecoration(
          color: Palette.ink,
          borderRadius: BorderRadius.circular(18),
          border: dark ? Border.all(color: Palette.sky.withValues(alpha: 0.5)) : null,
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Palette.mist),
          child: child,
        ),
      ),
    );
  }
}

/// Waiting numbers in call order, filterable by service.
class _WaitingList extends StatelessWidget {
  const _WaitingList({required this.queue, required this.filter, required this.onFilter});

  final StationQueue queue;
  final String? filter;
  final ValueChanged<String?> onFilter;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final all = queue.waiting;
    final shown = [
      for (final e in all)
        if (filter == null || e.serviceLetter == filter) e,
    ];
    // Services that actually have someone waiting, with how many.
    final counts = <String, ({String name, int n})>{};
    for (final e in all) {
      final old = counts[e.serviceLetter];
      counts[e.serviceLetter] = (name: e.serviceName, n: (old?.n ?? 0) + 1);
    }
    final letters = counts.keys.toList()..sort();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Waiting (${all.length})', style: text.titleLarge),
            Text('Priority lane first, then place in line at this station.', style: text.bodySmall),
            if (letters.length > 1) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('All services (${all.length})'),
                    selected: filter == null,
                    onSelected: (_) => onFilter(null),
                  ),
                  for (final l in letters)
                    Tooltip(
                      message: counts[l]!.name,
                      child: ChoiceChip(
                        label: Text('$l (${counts[l]!.n})'),
                        selected: filter == l,
                        onSelected: (_) => onFilter(filter == l ? null : l),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  all.isEmpty ? 'No one is waiting.' : 'No one is waiting for this service.',
                  style: text.bodyLarge,
                ),
              )
            else
              for (final (i, e) in shown.indexed) ...[
                if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: _EntryRow(
                    position: all.indexOf(e) + 1,
                    entry: e,
                    trailing: [
                      if (e.isPriority) _Tag('Priority', c.priority),
                      if (e.waitingSince != null)
                        Text(
                          Fmt.minutes(DateTime.now().difference(e.waitingSince!).inMinutes.clamp(0, 9999)),
                          style: text.bodyMedium,
                        ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _SkippedList extends StatelessWidget {
  const _SkippedList({required this.entries, required this.canAct, required this.onPutBack});

  final List<QueueEntry> entries;
  final bool canAct;
  final ValueChanged<QueueEntry> onPutBack;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Skipped (${entries.length})', style: text.titleLarge),
            const SizedBox(height: 8),
            if (entries.isEmpty)
              Text('None.', style: text.bodyLarge)
            else
              for (final e in entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: _EntryRow(
                    entry: e,
                    trailing: [
                      TextButton(onPressed: canAct ? () => onPutBack(e) : null, child: const Text('Put back in queue')),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// The service a number belongs to: its letter and name.
class _ServiceChip extends StatelessWidget {
  const _ServiceChip(this.letter, this.name, {this.compact = false});

  final String letter;
  final String name;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.fromLTRB(4, 3, compact ? 10 : 12, 3),
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: scheme.secondary,
            foregroundColor: scheme.onSecondary,
            child: Text(letter, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(name, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13),
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, color: scheme.secondary),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.secondary),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(message, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

/// One number in a list: [position], queue number, service, then [trailing] (tags, time, buttons).
/// On a narrow screen the service moves under the number so nothing is cut off.
class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.trailing, this.position});

  final QueueEntry entry;
  final int? position;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final number = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (position != null)
          SizedBox(
            width: 28,
            child: Text('$position', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        Text(entry.queueLabel, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
      ],
    );
    final chip = _ServiceChip(entry.serviceLetter, entry.serviceName, compact: true);
    return LayoutBuilder(
      builder: (context, size) {
        if (size.maxWidth >= 460) {
          return Row(
            children: [
              SizedBox(width: (position != null ? 28 : 0) + 84, child: number),
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: chip),
              ),
              for (final t in trailing) Padding(padding: const EdgeInsets.only(left: 12), child: t),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [number, ...trailing],
            ),
            const SizedBox(height: 6),
            chip,
          ],
        );
      },
    );
  }
}
