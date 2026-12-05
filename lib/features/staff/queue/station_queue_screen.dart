import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/session.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/station_queue_source.dart';
import '../widgets/door_panel.dart';
import '../widgets/live_chip.dart';
import '../widgets/reason_dialog.dart';
import '../widgets/staff_page.dart';

/// Station queue (Fig. 10, 11): one station's live queue, with every station one tap away.
///
/// Stations (where patients wait) and services (what they came for) are kept apart on screen:
/// the picker is by station, each number carries its service, and the waiting list can be
/// filtered by service. The queue number stays the same as a patient moves from station to station.
///
/// Layout: the station picker is one short row, so the number being served and its buttons are
/// on the first screen of a laptop. Call next always sits at the top of the waiting list.
/// Keys on a desk PC: N call next, S start service, C complete the step, R recall.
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
  String? _serviceFilter;
  StreamSubscription<void>? _sub;
  Timer? _timer;

  /// The action running now (for example `start:12`), so its button shows a spinner and every
  /// other button waits. Null when nothing runs.
  String? _working;
  bool get _busy => _working != null;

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

  /// True for a station this health worker is assigned to (shown as "Yours" on the picker).
  bool _isMine(String stationId) => _mine != null && _mine!.contains(stationId);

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
  /// and any other error is shown in plain words. The buttons stay off until the reload is done,
  /// so a quick second click never lands on the button that replaced the first one.
  Future<void> _act(String key, Future<Object?> Function() action, {String? done, SnackBarAction? undo}) async {
    if (_busy) return;
    setState(() => _working = key);
    try {
      await action();
      if (done != null && mounted) _toast(done, undo: undo);
    } on Object catch (e) {
      if (mounted) _toast(QueueActionException.unexpected(e).message);
    } finally {
      await _load();
      if (mounted) setState(() => _working = null);
    }
  }

  void _toast(String message, {SnackBarAction? undo}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        action: undo,
        // Long enough to read and undo, then it goes by itself.
        duration: Duration(seconds: undo == null ? 4 : 8),
        persist: false,
      ),
    );

  // ---------------------------------------------------------------- actions (buttons and keys)

  void _callNext(StationQueue queue) => _act('call', () async {
    final called = await widget.source.callNext(queue.station.stationId);
    if (!called && mounted) _toast('No one is waiting.');
    return called;
  });

  void _start(QueueEntry e) =>
      _act('start:${e.entryId}', () => widget.source.startService(e.entryId), done: '${e.queueLabel}: service started');

  void _recall(QueueEntry e) => _act(
    'recall:${e.entryId}',
    () => widget.source.recall(e.entryId),
    done: '${e.queueLabel} shown again on the display',
  );

  void _complete(QueueEntry e, String stationName) => _act(
    'complete:${e.entryId}',
    () => widget.source.completeStep(e.entryId),
    done: '${e.queueLabel}: step completed',
    undo: SnackBarAction(
      label: 'Undo',
      onPressed: () => _act(
        'undo:${e.entryId}',
        () => widget.source.reopen(e.entryId, reason: 'Completed by mistake, undone right away'),
        done: '${e.queueLabel} is waiting at $stationName again, in its old place',
      ),
    ),
  );

  Future<void> _skip(QueueEntry e) async {
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Skip ${e.queueLabel}?'),
        content: SizedBox(
          width: 420,
          child: Text(
            '${e.queueLabel} leaves the display and moves to Skipped. '
            'If the patient comes back, put the number back from Skipped: it keeps its old place.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
            onPressed: () => Navigator.pop(c, true),
            child: Text('Skip ${e.queueLabel}'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _act(
      'skip:${e.entryId}',
      () => widget.source.skip(e.entryId),
      done: '${e.queueLabel} skipped',
      undo: SnackBarAction(
        label: 'Put back',
        onPressed: () => _act(
          'putback:${e.entryId}',
          () => widget.source.putBack(e.entryId, reason: 'Skipped by mistake, put back right away'),
          done: '${e.queueLabel} is back in its old place',
        ),
      ),
    );
  }

  Future<void> _transfer(QueueEntry e, StationQueue queue, List<QueueStation> stations) async {
    final r = await _askStationAndReason(
      'Transfer ${e.queueLabel} to the correct station',
      yes: 'Transfer',
      note:
          '${e.queueLabel} keeps its number. It joins the end of the line at the station you choose '
          '(the priority lane still goes first).',
      reasonHint: 'For example: needs Laboratory first',
      stations: [
        for (final s in stations)
          if (s.stationId != queue.station.stationId) s,
      ],
    );
    if (r == null) return;
    final to = stations.where((s) => s.stationId == r.station).firstOrNull;
    await _act(
      'transfer:${e.entryId}',
      () => widget.source.transfer(e.entryId, r.station!, reason: r.reason),
      done: '${e.queueLabel} transferred to ${to?.name ?? 'the other station'} with the same number',
    );
  }

  Future<void> _putBack(QueueEntry e) async {
    final reason = await askReason(
      context,
      title: 'Put ${e.queueLabel} back in the queue',
      yes: 'Put back',
      note: '${e.queueLabel} goes back to its old place in line.',
      hint: 'For example: the patient came back',
    );
    if (reason == null) return;
    await _act(
      'putback:${e.entryId}',
      () => widget.source.putBack(e.entryId, reason: reason),
      done: '${e.queueLabel} is back in its old place',
    );
  }

  /// A reason plus a station: required with [stations] (transfer), optional with [moveTo] (pause).
  /// Null when cancelled. Other reasons on the staff site use [askReason].
  Future<({String reason, String? station})?> _askStationAndReason(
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
                  // First field, so it gets the focus first.
                  DropdownButtonFormField<String>(
                    autofocus: true,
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
                  autofocus: stations == null,
                  decoration: InputDecoration(labelText: 'Reason', hintText: reasonHint),
                  validator: requiredReason,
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
    final r = await _askStationAndReason(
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
    await _act('pause', () async {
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
    if (await askConfirm(context, title: 'Resume $name?', yes: 'Resume station')) {
      await _act('resume', () => widget.source.resume(queue.station.stationId), done: '$name is open again');
    }
  }

  /// Why Call next is off, if it is. The database does not stop a second call, so the screen does.
  String? _callBlocked(StationQueue queue, bool canAct) {
    if (!canAct || queue.waiting.isEmpty) return null;
    if (queue.station.isPaused) return 'Calling is off while the station is paused.';
    if (queue.hasRoom) return null;
    final active = queue.active;
    return active.length == 1
        ? 'Finish or skip ${active.first.queueLabel} before calling the next number.'
        : 'Finish or skip a current number before calling the next one.';
  }

  /// The keys of a desk PC. Each does what its button does, and only when that button is on.
  Map<ShortcutActivator, VoidCallback> _keys(StationQueue queue, bool canAct) {
    if (!canAct || _busy) return const {};
    final called = queue.active.where((e) => e.status == 'called').firstOrNull;
    final serving = queue.active.where((e) => e.status == 'in_service').firstOrNull;
    final limit = queue.recallLimit;
    return {
      if (queue.waiting.isNotEmpty && _callBlocked(queue, canAct) == null)
        const SingleActivator(LogicalKeyboardKey.keyN): () => _callNext(queue),
      if (called != null) const SingleActivator(LogicalKeyboardKey.keyS): () => _start(called),
      if (called != null && (limit == null || called.recallCount < limit))
        const SingleActivator(LogicalKeyboardKey.keyR): () => _recall(called),
      if (serving != null) const SingleActivator(LogicalKeyboardKey.keyC): () => _complete(serving, queue.station.name),
    };
  }

  @override
  Widget build(BuildContext context) {
    final stations = _stations;
    final queue = _queue;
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
    // Key hints only where there is a keyboard: a desk PC or laptop.
    final showKeys = MediaQuery.sizeOf(context).width >= 900;
    return CallbackShortcuts(
      bindings: _keys(queue, canAct),
      child: Focus(
        autofocus: true,
        child: StaffPage(
          title: 'Station queues',
          intro: 'The letter of a queue number is the service. The number stays the same from station to station.',
          status: LiveChip(sample: widget.source.isSample, reconnecting: _error != null),
          bandChildren: [
            _StationPicker(
              stations: stations,
              selectedId: queue.station.stationId,
              canAct: _canAct,
              isMine: _isMine,
              onPick: (id) => context.go(Routes.station(id)),
              action: canAct && !queue.station.isPaused
                  ? OutlinedButton.icon(
                      onPressed: _busy ? null : () => _pause(queue, stations),
                      icon: const Icon(Icons.pause_circle_outline),
                      label: const Text('Pause station'),
                    )
                  : null,
            ),
          ],
          children: [
            if (queue.station.isPaused)
              _PausedBanner(station: queue.station, onResume: canAct && !_busy ? () => _resume(queue) : null),
            if (queue.station.isPaused && !canAct) const SizedBox(height: 12),
            if (!canAct)
              const _Banner(
                icon: Icons.visibility_outlined,
                text: 'View only. You are not assigned to this station, so you cannot call or change numbers here.',
              ),
            if (queue.station.isPaused || !canAct) const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, size) {
                final left = _NowServing(
                  queue: queue,
                  canAct: canAct && !_busy,
                  viewOnly: !canAct,
                  working: _working,
                  showKeys: showKeys,
                  onStart: _start,
                  onRecall: _recall,
                  onSkip: _skip,
                  onComplete: (e) => _complete(e, queue.station.name),
                  onTransfer: (e) => _transfer(e, queue, stations),
                  onOpenRecord: (e) => context.go(Routes.stationVisit(queue.station.stationId, '${e.visitId}')),
                );
                final right = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WaitingList(
                      queue: queue,
                      filter: filter,
                      onFilter: (letter) => setState(() => _serviceFilter = letter),
                      callNext: _CallNext(
                        enabled: canAct && !_busy && queue.waiting.isNotEmpty && _callBlocked(queue, canAct) == null,
                        working: _working == 'call',
                        showKeys: showKeys,
                        onPressed: () => _callNext(queue),
                      ),
                      blocked: _callBlocked(queue, canAct),
                    ),
                    const SizedBox(height: 16),
                    _SkippedList(entries: queue.skipped, canAct: canAct && !_busy, onPutBack: _putBack),
                    if (queue.services.isNotEmpty) ...[const SizedBox(height: 8), _Services(queue)],
                  ],
                );
                return size.maxWidth >= 900
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: left),
                          const SizedBox(width: 16),
                          Expanded(child: right),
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
    );
  }
}

// ------------------------------------------------------------------ pieces

/// Every station in one short row: step number, name, how many wait and who is being served,
/// then Pause station. Chosen once a shift, so it stays small; the work is under it.
class _StationPicker extends StatelessWidget {
  const _StationPicker({
    required this.stations,
    required this.selectedId,
    required this.canAct,
    required this.isMine,
    required this.onPick,
    this.action,
  });

  final List<QueueStation> stations;
  final String selectedId;
  final bool Function(String stationId) canAct, isMine;
  final ValueChanged<String> onPick;

  /// Pause station, when this person may pause it.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    Widget tab(QueueStation s) => Semantics(
      button: true,
      selected: s.stationId == selectedId,
      label: 'Station ${s.stepOrder} of ${stations.length}, ${s.name}, ${s.waitingCount} waiting',
      child: _StationTab(
        station: s,
        selected: s.stationId == selectedId,
        viewOnly: !canAct(s.stationId),
        mine: isMine(s.stationId),
        onTap: () => onPick(s.stationId),
      ),
    );
    return LayoutBuilder(
      builder: (context, size) {
        const gap = 8.0;
        // One row with Pause at the end on a desk PC or laptop; two columns, then Pause under them, on a small screen.
        if (size.maxWidth >= 860) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, s) in stations.indexed) ...[
                  if (i > 0) const SizedBox(width: gap),
                  Expanded(child: tab(s)),
                ],
                if (action != null) ...[const SizedBox(width: 16), Center(child: action)],
              ],
            ),
          );
        }
        final columns = size.maxWidth >= 480 ? 2 : 1;
        final width = (size.maxWidth - gap * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [for (final s in stations) SizedBox(width: width, child: tab(s))],
            ),
            if (action != null) ...[const SizedBox(height: 12), Align(alignment: Alignment.centerRight, child: action)],
          ],
        );
      },
    );
  }
}

/// One station in the picker. The open one is filled.
class _StationTab extends StatelessWidget {
  const _StationTab({
    required this.station,
    required this.selected,
    required this.viewOnly,
    required this.mine,
    required this.onTap,
  });

  final QueueStation station;
  final bool selected, viewOnly, mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = station;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final on = selected ? scheme.onPrimary : scheme.onSurface;
    final quiet = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    // The step circle grows with the text size, like the words beside it.
    final circle = MediaQuery.textScalerOf(context).scale(24);
    return Material(
      color: selected ? scheme.primary : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? scheme.primary : scheme.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: circle,
                height: circle,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: on, width: 2),
                ),
                child: Text('${s.stepOrder}', style: text.labelLarge?.copyWith(color: on, height: 1)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name, style: text.titleSmall?.copyWith(color: on, height: 1.25)),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '${s.waitingCount} waiting · '),
                          if (s.nowServing == null)
                            const TextSpan(text: 'No one called')
                          else
                            TextSpan(text: s.nowServing, style: _numberStyle),
                        ],
                      ),
                      style: text.bodyMedium?.copyWith(color: quiet),
                    ),
                    if (s.isPaused || viewOnly || mine) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (s.isPaused) _Tag('Paused', selected ? scheme.onPrimary : c.called, onFill: selected),
                          if (mine) _Tag('Yours', selected ? scheme.onPrimary : scheme.secondary, onFill: selected),
                          if (viewOnly) _Tag('View only', quiet, onFill: selected),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Queue numbers everywhere use the display face, so a zero looks the same in the list as on the big panel.
const _numberStyle = TextStyle(fontFamily: AppTheme.displayFont, fontFeatures: [FontFeature.tabularFigures()]);

/// Which services pass through this station.
class _Services extends StatelessWidget {
  const _Services(this.queue);

  final StationQueue queue;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Theme(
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
          Wrap(spacing: 8, runSpacing: 8, children: [for (final s in queue.services) _ServiceChip(s.letter, s.name)]),
        ],
      ),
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

/// The patients being called or served, each on the staff "door" panel of the landing page.
/// With no one at the station, the panel says so and points to Call next.
class _NowServing extends StatelessWidget {
  const _NowServing({
    required this.queue,
    required this.canAct,
    required this.viewOnly,
    required this.working,
    required this.showKeys,
    required this.onStart,
    required this.onRecall,
    required this.onSkip,
    required this.onComplete,
    required this.onTransfer,
    required this.onOpenRecord,
  });

  final StationQueue queue;
  final bool canAct, viewOnly, showKeys;
  final String? working;
  final ValueChanged<QueueEntry> onStart, onRecall, onSkip, onComplete, onTransfer, onOpenRecord;

  @override
  Widget build(BuildContext context) {
    final active = queue.active;
    if (active.isEmpty) {
      final next = queue.waiting.firstOrNull;
      return DoorPanel(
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
                Text(
                  next == null
                      ? 'New numbers show up in the waiting list by themselves.'
                      : 'Press Call next to call ${next.queueLabel}.',
                  style: text.bodyLarge,
                ),
              ],
            );
          },
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in active.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          DoorPanel(child: Builder(builder: (context) => _currentBody(context, e))),
        ],
      ],
    );
  }

  /// One number being called or served, with the actions its status allows, right under the number.
  Widget _currentBody(BuildContext context, QueueEntry e) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final calling = e.status == 'called';
    final color = c.forStatus(e.status);
    final limit = queue.recallLimit;
    final atLimit = limit != null && e.recallCount >= limit;
    Widget icon(String key, IconData data) => working == '$key:${e.entryId}'
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Icon(data);
    final recall = Tooltip(
      message: showKeys ? 'Show the number again on the display (key R)' : 'Show the number again on the display',
      child: OutlinedButton.icon(
        onPressed: canAct && !atLimit ? () => onRecall(e) : null,
        icon: icon('recall', Icons.campaign_outlined),
        label: Semantics(
          label: limit == null
              ? 'Recall, used ${e.recallCount} times'
              : 'Recall, used ${e.recallCount} of $limit times',
          child: ExcludeSemantics(
            // No key box here: it would make the label wrap beside Skip. The key is in the tooltip.
            child: Text(limit == null ? 'Recall (${e.recallCount})' : 'Recall (${e.recallCount}/$limit)'),
          ),
        ),
      ),
    );
    // At the recall limit, Skip is the next step, so it becomes the strong button.
    final skip = atLimit
        ? FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError),
            onPressed: canAct ? () => onSkip(e) : null,
            icon: icon('skip', Icons.skip_next_outlined),
            label: const Text('Skip'),
          )
        : OutlinedButton.icon(
            style: AppTheme.danger(context),
            onPressed: canAct ? () => onSkip(e) : null,
            icon: icon('skip', Icons.skip_next_outlined),
            label: const Text('Skip'),
          );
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
                  Flexible(
                    child: Text(
                      calling ? 'Now calling' : 'In service',
                      style: text.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            if (e.isPriority) _Tag('Priority', c.priority),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            e.queueLabel,
            style: text.displayLarge?.copyWith(
              fontSize: 80,
              height: 1.1,
              letterSpacing: -1.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              [
                e.patientName ?? 'Name not available',
                if (e.ageSex != null && e.ageSex!.isNotEmpty) e.ageSex!,
              ].join(' · '),
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            _ServiceChip(e.serviceLetter, e.serviceName),
          ],
        ),
        const SizedBox(height: 4),
        Text('Check the number and name privately. Never call out the name.', style: text.bodyMedium),
        if (calling && atLimit)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Recall limit reached. Skip this number; it can be put back later.',
              style: text.bodyMedium?.copyWith(color: _panelRed, fontWeight: FontWeight.w700),
            ),
          ),
        const SizedBox(height: 16),
        if (calling) ...[
          // The step that moves the patient on is the widest button; the others are under it.
          FilledButton.icon(
            onPressed: canAct ? () => onStart(e) : null,
            icon: icon('start', Icons.how_to_reg_outlined),
            label: _Label('Patient is here: start service', 'S', showKeys),
          ),
          const SizedBox(height: 12),
          _Pair(recall, skip),
        ] else ...[
          FilledButton.icon(
            onPressed: canAct ? () => onComplete(e) : null,
            icon: icon('complete', Icons.check),
            label: _Label('Complete this step', 'C', showKeys),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => onOpenRecord(e),
            icon: const Icon(Icons.assignment_outlined),
            label: Text(viewOnly ? 'View service record' : 'Open service record'),
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: canAct ? () => onTransfer(e) : null,
            icon: icon('transfer', Icons.swap_horiz),
            label: const Text('Wrong station: transfer'),
          ),
        ),
      ],
    );
  }
}

/// Red text on the ink panel: lighter than the theme's red so it reads at 4.5:1 or more.
const _panelRed = Color(0xFFFCA5A5);

/// A button's words, with its key (N, S, C, R) after them on a desk PC.
class _Label extends StatelessWidget {
  const _Label(this.text, this.keyName, this.showKey);

  final String text, keyName;
  final bool showKey;

  @override
  Widget build(BuildContext context) {
    if (!showKey) return Text(text);
    final color = DefaultTextStyle.of(context).style.color ?? Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(text)),
        const SizedBox(width: 10),
        ExcludeSemantics(
          child: Tooltip(
            message: 'Key $keyName',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: color.withValues(alpha: .7)),
              ),
              child: Text(keyName, style: TextStyle(fontSize: 15, color: color, height: 1.2)),
            ),
          ),
        ),
      ],
    );
  }
}

/// Call next, with a spinner while it runs.
class _CallNext extends StatelessWidget {
  const _CallNext({required this.enabled, required this.working, required this.showKeys, required this.onPressed});

  final bool enabled, working, showKeys;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: enabled ? onPressed : null,
    icon: working
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
        : const Icon(Icons.campaign_outlined),
    label: _Label('Call next', 'N', showKeys),
  );
}

/// Waiting numbers in call order, filterable by service. Call next sits at its top in every state,
/// so the most used button never moves.
class _WaitingList extends StatelessWidget {
  const _WaitingList({
    required this.queue,
    required this.filter,
    required this.onFilter,
    required this.callNext,
    required this.blocked,
  });

  final StationQueue queue;
  final String? filter;
  final ValueChanged<String?> onFilter;
  final Widget callNext;

  /// Why Call next is off, if it is.
  final String? blocked;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final all = queue.waiting;
    final next = all.firstOrNull;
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
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Waiting (${all.length})', style: text.titleLarge),
                    if (next != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'Next in line: '),
                            TextSpan(
                              text: next.queueLabel,
                              style: _numberStyle.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        style: text.bodyLarge,
                      ),
                  ],
                ),
                callNext,
              ],
            ),
            if (blocked != null) ...[const SizedBox(height: 8), Text(blocked!, style: text.bodyMedium)],
            const SizedBox(height: 8),
            Text('Priority lane first, then place in line at this station.', style: text.bodyMedium),
            if (letters.length > 1) ...[
              const SizedBox(height: 12),
              // One field with the full service names: compact, and nothing needs a mouse hover.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: DropdownButtonFormField<String?>(
                  key: ValueKey('filter-${queue.station.stationId}-$filter'),
                  initialValue: filter,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Show'),
                  items: [
                    DropdownMenuItem(child: Text('All services (${all.length})')),
                    for (final l in letters)
                      DropdownMenuItem(
                        value: l,
                        child: Text('$l · ${counts[l]!.name} (${counts[l]!.n})', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: onFilter,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  all.isEmpty
                      ? 'No one is waiting. New numbers show up here by themselves.'
                      : 'No one is waiting for this service.',
                  style: text.bodyLarge,
                ),
              )
            else ...[
              const _ListHeader(),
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
          ],
        ),
      ),
    );
  }
}

/// Two buttons sharing a row, or one above the other when there is no room.
class _Pair extends StatelessWidget {
  const _Pair(this.first, this.second);

  final Widget first, second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxWidth >= 340 * MediaQuery.textScalerOf(context).scale(16) / 16
        ? Row(
            children: [
              Expanded(child: first),
              const SizedBox(width: 12),
              Expanded(child: second),
            ],
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [first, const SizedBox(height: 12), second]),
  );
}

/// The width a waiting row needs to show as a table; narrower, the service moves under the number.
const _tableWidth = 390.0;
const _placeWidth = 44.0;
const _numberWidth = 100.0;

/// What each column of the waiting list is. Hidden when the rows stack on a phone.
class _ListHeader extends StatelessWidget {
  const _ListHeader();

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.5);
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return LayoutBuilder(
      builder: (context, size) => size.maxWidth < _tableWidth * scale
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: _placeWidth * scale,
                    child: Text('Place', style: style),
                  ),
                  SizedBox(
                    width: _numberWidth * scale,
                    child: Text('Number', style: style),
                  ),
                  Expanded(child: Text('Service', style: style)),
                  Text('Waiting for', style: style),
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

/// The service a number belongs to: its letter and name. Outlined, so it shows on a card and on the ink panel.
class _ServiceChip extends StatelessWidget {
  const _ServiceChip(this.letter, this.name);

  final String letter;
  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 3, 12, 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: scheme.secondary,
            foregroundColor: scheme.onSecondary,
            child: Text(letter, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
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

/// A small word in a box: Priority, Paused, Yours, View only. On a plain fill so the words keep
/// their contrast on any background; [onFill] is for the filled (selected) station tab.
class _Tag extends StatelessWidget {
  const _Tag(this.label, this.color, {this.onFill = false});

  final String label;
  final Color color;
  final bool onFill;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: onFill ? null : Theme.of(context).colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 15),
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
    // The number column grows with the text size, so large text is not cut off.
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.5);
    Widget number(double place) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (position != null)
          SizedBox(
            width: place * scale,
            child: Text('$position', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        Text(
          entry.queueLabel,
          style: text.titleMedium?.merge(_numberStyle).copyWith(fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ],
    );
    // The letter is already in the number, so the row needs only the name.
    final chip = Text(entry.serviceName, style: text.bodyMedium);
    return LayoutBuilder(
      builder: (context, size) {
        if (size.maxWidth >= _tableWidth * scale) {
          return Row(
            children: [
              SizedBox(
                width: ((position != null ? _placeWidth : 0) + _numberWidth) * scale,
                child: number(_placeWidth),
              ),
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
              children: [number(28), ...trailing],
            ),
            const SizedBox(height: 6),
            chip,
          ],
        );
      },
    );
  }
}
