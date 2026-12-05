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
import '../../../core/widgets/paragraph.dart';

/// Station queue (Fig. 10, 11): one station's live queue, with every station one tap away.
///
/// Stations (where patients wait) and services (what they came for) are kept apart on screen:
/// the picker is by station, each number carries its service, and the waiting list can be
/// filtered by service. The queue number stays the same as a patient moves from station to station.
///
/// Layout: the station picker is one short row, so the number being served and its buttons are
/// on the first screen of a laptop. What was just done (or what failed) shows in one line on the
/// panel, under the buttons, where the eyes already are. Undo there works until the next action
/// or for two minutes, whichever comes first, so an old Undo can never act on a later moment.
/// Keys on a desk PC: N call next, S start service, C complete the step, R recall.
class StationQueueScreen extends StatefulWidget {
  const StationQueueScreen({super.key, required this.source, this.stationId});

  final StationQueueSource source;

  /// From the address. Null or unknown opens the first station this person works at.
  final String? stationId;

  @override
  State<StationQueueScreen> createState() => _StationQueueScreenState();
}

/// What was just done (or what went wrong), shown on the panel until the next action.
/// [actionLabel] is Undo, Put back or Try again.
class _Note {
  const _Note(this.text, {this.error = false, this.actionLabel, this.onAction});

  final String text;
  final bool error;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// The same words once Undo or Try again has expired.
  _Note withoutAction() => _Note(text, error: error);
}

/// How long Undo, Put back and Try again stay on offer.
const _actionTime = Duration(minutes: 2);

class _StationQueueScreenState extends State<StationQueueScreen> {
  List<QueueStation>? _stations;
  Set<String>? _mine;
  StationQueue? _queue;
  String? _error;
  String? _serviceFilter;
  StreamSubscription<void>? _sub;
  Timer? _timer;
  _Note? _note;
  Timer? _noteTimer;

  /// One key per number on a panel, so the "2 numbers active" line can scroll to each.
  final _panelKeys = <int, GlobalKey>{};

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
    _noteTimer?.cancel();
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

  /// Shows [note]. Its Undo, Put back or Try again expires after [_actionTime].
  void _say(_Note? note) {
    _noteTimer?.cancel();
    setState(() => _note = note);
    if (note?.onAction == null) return;
    _noteTimer = Timer(_actionTime, () {
      if (mounted && identical(_note, note)) setState(() => _note = note!.withoutAction());
    });
  }

  /// Runs one action, then reloads. [what] names the action for an error ("complete A-014").
  /// Every action first clears the last note, so an Undo never outlives the moment it belongs to.
  /// [done] is the note after success; [then] builds it from the reloaded queue instead.
  /// A refusal from the database is shown, never swallowed; a lost connection offers Try again.
  /// The buttons stay off until the reload is done, so a quick second click never lands on the
  /// button that replaced the first one.
  Future<void> _act(
    String key,
    Future<Object?> Function() action, {
    required String what,
    _Note? done,
    _Note? Function(StationQueue queue)? then,
  }) async {
    if (_busy) return;
    _noteTimer?.cancel();
    setState(() {
      _working = key;
      _note = null;
    });
    var note = done;
    var failed = false;
    try {
      await action();
    } on Object catch (e) {
      failed = true;
      final message = QueueActionException.unexpected(e).message;
      final retry = message == QueueActionException.offline || message == QueueActionException.unknown;
      note = _Note(
        switch (message) {
          QueueActionException.offline => 'Could not $what: no connection to the server.',
          QueueActionException.unknown => 'Could not $what. Something went wrong.',
          _ => 'Could not $what. $message',
        },
        error: true,
        actionLabel: retry ? 'Try again' : null,
        onAction: retry ? () => _act(key, action, what: what, done: done, then: then) : null,
      );
    }
    await _load();
    if (!mounted) return;
    final queue = _queue;
    if (!failed && then != null && queue != null) note = then(queue);
    setState(() => _working = null);
    _say(note);
  }

  // ---------------------------------------------------------------- actions (buttons and keys)

  /// The panel itself shows the number called, so success needs no note.
  void _callNext(StationQueue queue) {
    var called = true;
    _act(
      'call',
      () async => called = await widget.source.callNext(queue.station.stationId),
      what: 'call the next number',
      then: (_) => called ? null : const _Note('No one is waiting.'),
    );
  }

  /// The panel itself turns to "In service", so success needs no note.
  void _start(QueueEntry e) => _act(
    'start:${e.entryId}',
    () => widget.source.startService(e.entryId),
    what: 'start service for ${e.queueLabel}',
  );

  void _recall(QueueEntry e) => _act(
    'recall:${e.entryId}',
    () => widget.source.recall(e.entryId),
    what: 'recall ${e.queueLabel}',
    done: _Note('${e.queueLabel} shown again on the display'),
  );

  /// Undo for a completed or transferred step (`reopen_step`): the number waits here again, in its
  /// old place. It is not called back by itself, so the note says plainly where it is in line.
  void _reopen(QueueEntry e, String why) => _act(
    'undo:${e.entryId}',
    () => widget.source.reopen(e.entryId, reason: why),
    what: 'undo for ${e.queueLabel}',
    then: (q) => _backInLine(q, e),
  );

  _Note _backInLine(StationQueue q, QueueEntry e) {
    final place = q.waiting.indexWhere((w) => w.entryId == e.entryId) + 1;
    if (place == 0) return _Note('${e.queueLabel} is back at ${q.station.name}.');
    if (place == 1) return _Note('${e.queueLabel} is back in line here, first in line.');
    final first = q.waiting.first;
    return _Note(
      '${e.queueLabel} is back in line here at place $place. '
      'Call next calls ${first.queueLabel} first${first.isPriority ? ' (priority lane)' : ''}.',
    );
  }

  void _complete(QueueEntry e) => _act(
    'complete:${e.entryId}',
    () => widget.source.completeStep(e.entryId),
    what: 'complete ${e.queueLabel}',
    done: _Note(
      '${e.queueLabel}: step completed here. It moves on to its next station.',
      actionLabel: 'Undo',
      onAction: () => _reopen(e, 'Completed by mistake, undone right away'),
    ),
  );

  Future<void> _skip(QueueEntry e) async {
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: _NumberText('Skip ${e.queueLabel}?'),
        content: SizedBox(
          width: 420,
          child: _NumberText(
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
      what: 'skip ${e.queueLabel}',
      done: _Note(
        '${e.queueLabel} skipped',
        actionLabel: 'Put back',
        onAction: () => _act(
          'putback:${e.entryId}',
          () => widget.source.putBack(e.entryId, reason: 'Skipped by mistake, put back right away'),
          what: 'put ${e.queueLabel} back',
          done: _Note('${e.queueLabel} is back in its old place'),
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
      reasonHint: 'For example: wrong service chosen',
      presets: const ['Wrong service chosen', 'Skipped a station', 'Sent back by the doctor'],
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
      what: 'transfer ${e.queueLabel}',
      done: _Note(
        '${e.queueLabel} transferred to ${to?.name ?? 'the other station'}, same number',
        actionLabel: 'Undo',
        onAction: () => _reopen(e, 'Transferred by mistake, undone right away'),
      ),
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
      what: 'put ${e.queueLabel} back',
      done: _Note('${e.queueLabel} is back in its old place'),
    );
  }

  /// A reason plus a station: required with [stations] (transfer), optional with [moveTo] (pause).
  /// [presets] fill the reason with one tap. Null when cancelled. Other reasons use [askReason].
  Future<({String reason, String? station})?> _askStationAndReason(
    String title, {
    required String yes,
    List<QueueStation>? stations,
    List<QueueStation>? moveTo,
    String? note,
    String? reasonHint,
    List<String> presets = const [],
  }) async {
    final form = GlobalKey<FormState>();
    final reason = TextEditingController();
    String? station;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: _NumberText(title),
        content: SizedBox(
          width: 440,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (note != null) ...[_NumberText(note), const SizedBox(height: 16)],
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
                if (presets.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final p in presets) ActionChip(label: Text(p), onPressed: () => reason.text = p)],
                  ),
                ],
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
      note:
          'Calling stops here. A patient being served now can still be completed. '
          'Waiting patients keep their place, and the display shows Paused.',
      reasonHint: 'For example: staff on break',
      presets: const ['Staff on break', 'Lunch break', 'Equipment problem'],
      moveTo: _canMoveWaiting && queue.waiting.isNotEmpty
          ? [
              for (final s in stations)
                if (s.stationId != queue.station.stationId) s,
            ]
          : null,
    );
    if (r == null) return;
    final to = stations.where((s) => s.stationId == r.station).firstOrNull;
    var moved = 0;
    await _act(
      'pause',
      () async => moved = await widget.source.pause(queue.station.stationId, reason: r.reason, moveTo: r.station),
      what: 'pause $name',
      then: (_) => _Note(
        to == null
            ? '$name is paused'
            : '$name is paused. $moved waiting ${moved == 1 ? 'patient' : 'patients'} moved to ${to.name}.',
      ),
    );
  }

  Future<void> _resume(StationQueue queue) async {
    final name = queue.station.name;
    if (await askConfirm(context, title: 'Resume $name?', yes: 'Resume station')) {
      await _act(
        'resume',
        () => widget.source.resume(queue.station.stationId),
        what: 'resume $name',
        done: _Note('$name is open again'),
      );
    }
  }

  /// Why Call next is off, if it is. The database does not stop a second call, so the screen does.
  /// A paused station says so (with since when and why) to everyone, even with no one waiting.
  String? _callBlocked(StationQueue queue, bool canAct) {
    final s = queue.station;
    if (s.isPaused) {
      final since = s.pausedAt == null ? 'Paused' : 'Paused since ${Fmt.time(s.pausedAt!)}';
      return '${[since, ?s.pauseReason].join(' · ')}. Calling is off; waiting patients keep their place.';
    }
    if (!canAct || queue.waiting.isEmpty) return null;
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
      if (serving != null) const SingleActivator(LogicalKeyboardKey.keyC): () => _complete(serving),
    };
  }

  /// Scrolls a number's panel into view (from the "2 numbers active" line).
  void _show(QueueEntry e) {
    final c = _panelKeys[e.entryId]?.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 250), alignment: 0.1);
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
    final blocked = _callBlocked(queue, canAct);
    final callNext = _CallNext(
      enabled: canAct && !_busy && queue.waiting.isNotEmpty && blocked == null,
      working: _working == 'call',
      showKeys: showKeys,
      onPressed: () => _callNext(queue),
    );
    for (final e in queue.active) {
      _panelKeys.putIfAbsent(e.entryId, GlobalKey.new);
    }
    return CallbackShortcuts(
      bindings: _keys(queue, canAct),
      child: Focus(
        autofocus: true,
        child: StaffPage(
          title: 'Station queues',
          // The last action is on the panel, not here, so the band never changes height.
          status: LiveChip(sample: widget.source.isSample, reconnecting: _error != null),
          bandChildren: [
            _StationPicker(
              stations: stations,
              selectedId: queue.station.stationId,
              extraActive: queue.active.length - 1,
              canAct: _canAct,
              isMine: _isMine,
              onPick: (id) => context.go(Routes.station(id)),
              // Pause and Resume share one place, so pausing never pushes the panel down.
              action: !canAct
                  ? null
                  : queue.station.isPaused
                  ? FilledButton.icon(
                      onPressed: _busy ? null : () => _resume(queue),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Resume station'),
                    )
                  : Tooltip(
                      message: 'Pause ${queue.station.name}',
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _pause(queue, stations),
                        icon: const Icon(Icons.pause_circle_outline),
                        label: const Text('Pause station'),
                      ),
                    ),
            ),
          ],
          children: [
            LayoutBuilder(
              builder: (context, size) {
                final left = _NowServing(
                  queue: queue,
                  canAct: canAct && !_busy,
                  viewOnly: !canAct,
                  working: _working,
                  showKeys: showKeys,
                  panelKeys: _panelKeys,
                  callNext: callNext,
                  blocked: blocked,
                  note: _note == null ? null : _NoteLine(_note!, enabled: !_busy),
                  onShow: _show,
                  onStart: _start,
                  onRecall: _recall,
                  onSkip: _skip,
                  onComplete: _complete,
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
                      // With no one at the station, Call next is on the panel, where the eyes are.
                      // While someone is served, it shows here only when it can be used (a station
                      // with two staff); otherwise the sentence alone says why calling waits.
                      callNext: queue.active.isNotEmpty && canAct && queue.waiting.isNotEmpty && blocked == null
                          ? callNext
                          : null,
                      blocked: queue.active.isEmpty ? null : blocked,
                    ),
                    if (queue.skipped.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      _SkippedList(entries: queue.skipped, canAct: canAct && !_busy, onPutBack: _putBack),
                    ],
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

/// Queue numbers everywhere use the display face, so a zero looks the same in a sentence as on the big panel.
const _numberStyle = TextStyle(fontFamily: AppTheme.displayFont, fontFeatures: [FontFeature.tabularFigures()]);

/// A queue number inside a sentence, such as A-014.
final _queueLabel = RegExp(r'\b[A-Z]{1,3}-\d{2,4}\b');

/// A sentence with queue numbers in it: each number is drawn in the number face, the rest as usual.
class _NumberText extends StatelessWidget {
  const _NumberText(this.text, {this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    text.splitMapJoin(
      _queueLabel,
      onMatch: (m) {
        spans.add(TextSpan(text: m[0], style: _numberStyle));
        return '';
      },
      onNonMatch: (t) {
        if (t.isNotEmpty) spans.add(TextSpan(text: t));
        return '';
      },
    );
    return Text.rich(TextSpan(children: spans), style: style);
  }
}

/// The last action, on the panel under its buttons: what was done (or what failed), with Undo,
/// Put back or Try again while that still makes sense. Only the words are announced to a screen
/// reader; the button is read as a button.
class _NoteLine extends StatelessWidget {
  const _NoteLine(this.note, {required this.enabled});

  final _Note note;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = note.error ? scheme.error : scheme.onSurface;
    final words = Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(note.error ? Icons.error_outline : Icons.check_circle_outline, color: color, size: 22),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _NumberText(
              note.text,
              style: text.bodyLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (note.onAction == null) return words;
    final button = TextButton(onPressed: enabled ? note.onAction : null, child: Text(note.actionLabel ?? 'Undo'));
    // The button on the same line as the words when there is room, so the note stays short;
    // under them on a narrow line, so the words are never squeezed.
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 400 * MediaQuery.textScalerOf(context).scale(16) / 16
          ? Row(
              children: [
                Expanded(child: words),
                const SizedBox(width: 8),
                button,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                words,
                Padding(padding: const EdgeInsets.only(left: 22), child: button),
              ],
            ),
    );
  }
}

/// Every station in one short row: step number, name, how many wait and who is being served,
/// then Pause station. Chosen once a shift, so it stays small; the work is under it.
class _StationPicker extends StatelessWidget {
  const _StationPicker({
    required this.stations,
    required this.selectedId,
    required this.extraActive,
    required this.canAct,
    required this.isMine,
    required this.onPick,
    this.action,
  });

  final List<QueueStation> stations;
  final String selectedId;

  /// More numbers active at the open station than the one its tab names.
  final int extraActive;
  final bool Function(String stationId) canAct, isMine;
  final ValueChanged<String> onPick;

  /// Pause station, when this person may pause it.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    /// Everything a tab shows, in words: for a screen reader, and for the list at large text sizes.
    String summary(QueueStation s, {bool long = true}) {
      final extra = s.stationId == selectedId ? extraActive : 0;
      return [
        long ? 'Station ${s.stepOrder} of ${stations.length}, ${s.name}' : '${s.stepOrder}. ${s.name}',
        '${s.waitingCount} waiting',
        if (s.nowServing == null) 'no one called' else 'serving ${s.nowServing}${extra > 0 ? ' and $extra more' : ''}',
        if (s.isPaused) 'paused',
        if (isMine(s.stationId)) 'yours',
        if (!canAct(s.stationId)) 'view only',
      ].join(long ? ', ' : ' · ');
    }

    Widget tab(QueueStation s) {
      final selected = s.stationId == selectedId;
      final extra = selected ? extraActive : 0;
      return Semantics(
        button: true,
        selected: selected,
        label: summary(s),
        onTap: () => onPick(s.stationId),
        child: ExcludeSemantics(
          child: _StationTab(
            station: s,
            selected: selected,
            extra: extra,
            viewOnly: !canAct(s.stationId),
            mine: isMine(s.stationId),
            onTap: () => onPick(s.stationId),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, size) {
        const gap = 8.0;
        // With large text, tabs would break words in the middle and push the panel down, so the
        // stations become one list field: one line tall, every word whole.
        if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
          return Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: DropdownButtonFormField<String>(
                  key: ValueKey('station-$selectedId'),
                  initialValue: selectedId,
                  isExpanded: true,
                  // Items as tall as their words, so the open list never cuts a station off.
                  itemHeight: null,
                  decoration: const InputDecoration(labelText: 'Station', isDense: true),
                  selectedItemBuilder: (context) => [
                    for (final s in stations)
                      Text(
                        '${s.stepOrder}. ${s.name} · ${s.waitingCount} waiting',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                  items: [
                    for (final s in stations)
                      DropdownMenuItem(value: s.stationId, child: Text(summary(s, long: false))),
                  ],
                  onChanged: (id) {
                    if (id != null && id != selectedId) onPick(id);
                  },
                ),
              ),
              ?action,
            ],
          );
        }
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

/// One station in the picker. The open one is filled. Fixed lines (name, then count and number on
/// one line that never wraps), so the row keeps its height after every call.
class _StationTab extends StatefulWidget {
  const _StationTab({
    required this.station,
    required this.selected,
    required this.extra,
    required this.viewOnly,
    required this.mine,
    required this.onTap,
  });

  final QueueStation station;
  final bool selected, viewOnly, mine;
  final int extra;
  final VoidCallback onTap;

  @override
  State<_StationTab> createState() => _StationTabState();
}

class _StationTabState extends State<_StationTab> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.station;
    final selected = widget.selected;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final on = selected ? scheme.onPrimary : scheme.onSurface;
    final quiet = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    // The step circle grows with the text size, like the words beside it.
    final circle = MediaQuery.textScalerOf(context).scale(24);
    final line = text.bodyMedium?.copyWith(color: quiet);
    return Material(
      color: selected ? scheme.primary : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        // A keyboard user sees a clear 3 px ring, like the one on buttons.
        side: _focused
            ? BorderSide(color: scheme.onSurface, width: 3, strokeAlign: BorderSide.strokeAlignOutside)
            : BorderSide(color: selected ? scheme.primary : scheme.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onTap,
        onFocusChange: (f) => setState(() => _focused = f),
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
                    Text(
                      s.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(color: on, height: 1.25),
                    ),
                    const SizedBox(height: 2),
                    // Count left, number right; on a very narrow tab the number goes under the count.
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          Text('${s.waitingCount} waiting', style: line),
                          Text(
                            s.nowServing == null
                                ? '—'
                                : '${s.nowServing}${widget.extra > 0 ? ' +${widget.extra}' : ''}',
                            style: line?.merge(_numberStyle).copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    if (s.isPaused || widget.viewOnly || widget.mine) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (s.isPaused) _Tag('Paused', selected ? scheme.onPrimary : c.called, onFill: selected),
                          if (widget.mine)
                            _Tag('Yours', selected ? scheme.onPrimary : scheme.secondary, onFill: selected),
                          if (widget.viewOnly) _Tag('View only', quiet, onFill: selected),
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

/// How numbers work, and which services pass through this station. Read once, so it is folded away.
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
        title: Paragraph(
          'How numbers work · ${queue.services.length} services pass through this station',
          style: text.bodyMedium?.copyWith(color: scheme.secondary, fontWeight: FontWeight.w700),
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: Alignment.centerLeft,
        children: [
          Paragraph(
            'The letter of a queue number is the service. The number stays the same from station to station. '
            'Call next takes the priority lane first, then place in line at this station.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final s in queue.services) _ServiceChip(s.letter, s.name)]),
        ],
      ),
    );
  }
}

/// The patients being called or served, each on the staff "door" panel of the landing page.
/// With no one at the station, the panel holds Call next itself. With two numbers active at once
/// (two staff calling at the same moment), a line at the top names both, so neither is missed.
/// The last action's [note] sits at the bottom of the first panel, under the buttons just used.
class _NowServing extends StatelessWidget {
  const _NowServing({
    required this.queue,
    required this.canAct,
    required this.viewOnly,
    required this.working,
    required this.showKeys,
    required this.panelKeys,
    required this.callNext,
    required this.blocked,
    required this.note,
    required this.onShow,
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
  final Map<int, GlobalKey> panelKeys;
  final Widget callNext;
  final String? blocked;
  final Widget? note;
  final ValueChanged<QueueEntry> onShow, onStart, onRecall, onSkip, onComplete, onTransfer, onOpenRecord;

  /// Said where the buttons would be, so a person who may only look knows why there are none.
  static const _viewOnly = 'View only. You are not assigned to this station.';

  Widget _viewOnlyLine(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const ExcludeSemantics(child: Icon(Icons.visibility_outlined)),
      const SizedBox(width: 10),
      Expanded(child: Paragraph(_viewOnly, style: Theme.of(context).textTheme.bodyMedium)),
    ],
  );

  /// The note under a thin line, so "what just happened" stays apart from the buttons.
  List<Widget> _noteBelow(BuildContext context) => [
    if (note != null) ...[
      const SizedBox(height: 16),
      Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
      const SizedBox(height: 8),
      note!,
    ],
  ];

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
                Text('Now calling', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('No one yet', style: text.displaySmall),
                const SizedBox(height: 8),
                if (next == null)
                  Paragraph('New numbers show up in the waiting list by themselves.', style: text.bodyLarge)
                else ...[
                  _NumberText('Next in line: ${next.queueLabel} · ${next.serviceName}', style: text.bodyLarge),
                  if (!viewOnly) ...[const SizedBox(height: 16), callNext],
                ],
                if (viewOnly) ...[const SizedBox(height: 16), _viewOnlyLine(context)],
                if (blocked != null) ...[const SizedBox(height: 8), _NumberText(blocked!, style: text.bodyMedium)],
                ..._noteBelow(context),
              ],
            );
          },
        ),
      );
    }
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    // With large text the chips show the number only (the dot's colour and each panel say the
    // status), so they stay on one line; a screen reader still hears the status.
    final short = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    String status(QueueEntry e) => e.status == 'called' ? 'Now calling' : 'In service';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active.length > 1) ...[
          Semantics(
            liveRegion: true,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${active.length} active:', style: text.titleMedium),
                for (final e in active)
                  ActionChip(
                    avatar: Icon(Icons.circle, size: 12, color: c.forStatus(e.status)),
                    label: Semantics(
                      label: '${e.queueLabel} · ${status(e)}',
                      child: ExcludeSemantics(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: e.queueLabel,
                                style: _numberStyle.copyWith(fontWeight: FontWeight.w700),
                              ),
                              if (!short) TextSpan(text: ' · ${status(e)}'),
                            ],
                          ),
                        ),
                      ),
                    ),
                    onPressed: () => onShow(e),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final (i, e) in active.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          DoorPanel(
            key: panelKeys[e.entryId],
            child: Builder(builder: (context) => _currentBody(context, e, first: i == 0)),
          ),
        ],
      ],
    );
  }

  /// One number being called or served, with the actions its status allows, right under the number.
  /// View only shows no action buttons at all, only the service record.
  Widget _currentBody(BuildContext context, QueueEntry e, {required bool first}) {
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final calling = e.status == 'called';
    final color = c.forStatus(e.status);
    final limit = queue.recallLimit;
    final atLimit = limit != null && e.recallCount >= limit;
    // The keys act on the first number in each state (see _keys), so only that panel shows them.
    final keysHere = showKeys && canAct && queue.active.firstWhere((a) => a.status == e.status).entryId == e.entryId;
    Widget icon(String key, IconData data) => working == '$key:${e.entryId}'
        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Icon(data);
    final start = _Label(atLimit ? 'Start service' : 'Patient is here: start service', 'S', keysHere);
    final recall = OutlinedButton.icon(
      onPressed: canAct ? () => onRecall(e) : null,
      icon: icon('recall', Icons.campaign_outlined),
      label: Semantics(
        label: limit == null ? 'Recall, used ${e.recallCount} times' : 'Recall, used ${e.recallCount} of $limit times',
        child: ExcludeSemantics(
          child: _Label(limit == null ? 'Recall ${e.recallCount}' : 'Recall ${e.recallCount}/$limit', 'R', keysHere),
        ),
      ),
    );
    final skip = OutlinedButton.icon(
      style: AppTheme.danger(context),
      onPressed: canAct ? () => onSkip(e) : null,
      icon: icon('skip', Icons.skip_next_outlined),
      label: const Text('Skip'),
    );
    final record = OutlinedButton.icon(
      onPressed: () => onOpenRecord(e),
      icon: const Icon(Icons.assignment_outlined),
      label: Text(viewOnly ? 'View record' : 'Open record'),
    );
    // Very large already; at large text sizes a little smaller, so the buttons stay on the first screen.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final privacy = Paragraph('Check the number and name privately. Never call out the name.', style: text.bodyMedium);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Status on the left; Transfer on the right, at the top, so it is never below the fold.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Semantics(
              liveRegion: true,
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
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
                  if (e.isPriority) _Tag('Priority', c.priority),
                ],
              ),
            ),
            if (!viewOnly)
              TextButton.icon(
                onPressed: canAct ? () => onTransfer(e) : null,
                icon: icon('transfer', Icons.swap_horiz),
                // The button keeps its own tap and focus for a screen reader; only the words are fuller.
                label: Semantics(
                  label: 'Wrong station: transfer ${e.queueLabel}',
                  child: const ExcludeSemantics(child: Text('Transfer')),
                ),
              ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            e.queueLabel,
            // Already very large; it does not grow with the text size, so the buttons stay on the first screen.
            textScaler: TextScaler.noScaling,
            style: text.displayLarge?.copyWith(
              fontSize: large ? 64 : 80,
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
            Paragraph(
              [
                e.patientName ?? 'Name not available',
                if (e.ageSex != null && e.ageSex!.isNotEmpty) e.ageSex!,
              ].join(' · '),
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            _ServiceChip(e.serviceLetter, e.serviceName),
          ],
        ),
        // Said once, on the first panel; staff read it all day. Under the name, or, with large text,
        // under the buttons, so the buttons stay on the first screen.
        if (first && !large) ...[const SizedBox(height: 4), privacy],
        if (viewOnly) ...[
          // The one thing to do first, then why there is nothing else.
          if (!calling) ...[const SizedBox(height: 16), record],
          const SizedBox(height: 16),
          _viewOnlyLine(context),
        ] else if (calling && atLimit) ...[
          // The patient did not come after every recall: Skip is the next step, so it leads. Calm amber
          // words, not an alarm; both buttons on one row so neither drops below the fold.
          const SizedBox(height: 12),
          Paragraph(
            'Recall limit reached. Skip, or start if the patient is here.',
            style: text.bodyMedium?.copyWith(color: c.called, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _Pair(
            FilledButton.icon(
              onPressed: canAct ? () => onSkip(e) : null,
              icon: icon('skip', Icons.skip_next_outlined),
              label: Text('Skip ${e.queueLabel}'),
            ),
            OutlinedButton.icon(
              onPressed: canAct ? () => onStart(e) : null,
              icon: icon('start', Icons.how_to_reg_outlined),
              label: start,
            ),
          ),
        ] else if (calling) ...[
          // The step that moves the patient on is the widest button; the others are under it.
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: canAct ? () => onStart(e) : null,
            icon: icon('start', Icons.how_to_reg_outlined),
            label: start,
          ),
          const SizedBox(height: 12),
          _Pair(recall, skip),
        ] else ...[
          const SizedBox(height: 16),
          // Side by side when there is room: the step that moves the patient on is the wider one.
          _Pair(
            FilledButton.icon(
              onPressed: canAct ? () => onComplete(e) : null,
              icon: icon('complete', Icons.check),
              label: _Label('Complete this step', 'C', keysHere),
            ),
            record,
            minWidth: 440,
            firstFlex: 3,
            secondFlex: 2,
          ),
        ],
        if (first) ..._noteBelow(context),
        if (first && large) ...[const SizedBox(height: 12), privacy],
      ],
    );
  }
}

/// A button's words, with its key (N, S, C, R) after them on a desk PC. No key box on a button
/// that is off, so it never suggests a key that does nothing.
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
        const SizedBox(width: 8),
        ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: color),
            ),
            child: Text(keyName, style: TextStyle(fontSize: 15, color: color, height: 1.2)),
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
    label: _Label('Call next', 'N', showKeys && enabled),
  );
}

/// Waiting numbers in call order, filterable by service. While a number is being served, Call next
/// sits at its top (off, with the reason); with no one at the station it is on the panel instead.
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
  final Widget? callNext;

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
                ?callNext,
              ],
            ),
            if (blocked != null) ...[const SizedBox(height: 8), _NumberText(blocked!, style: text.bodyMedium)],
            if (letters.length > 1) ...[
              const SizedBox(height: 12),
              // One field with the full service names: compact, and nothing needs a mouse hover.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: DropdownButtonFormField<String?>(
                  key: ValueKey('filter-${queue.station.stationId}-$filter'),
                  initialValue: filter,
                  isExpanded: true,
                  itemHeight: null,
                  // Dense: a light control over a short list, not a form field that outweighs it.
                  decoration: const InputDecoration(labelText: 'Show', isDense: true),
                  selectedItemBuilder: (context) => [
                    Text('All services (${all.length})', maxLines: 1, overflow: TextOverflow.ellipsis),
                    for (final l in letters)
                      Text('$l · ${counts[l]!.name} (${counts[l]!.n})', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                  items: [
                    DropdownMenuItem(child: Text('All services (${all.length})')),
                    for (final l in letters)
                      DropdownMenuItem(value: l, child: Text('$l · ${counts[l]!.name} (${counts[l]!.n})')),
                  ],
                  onChanged: onFilter,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Paragraph(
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
                        Paragraph(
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
  const _Pair(this.first, this.second, {this.minWidth = 340, this.firstFlex = 1, this.secondFlex = 1});

  final Widget first, second;

  /// The width both need side by side, at normal text size.
  final double minWidth;

  /// How the width is shared between the two.
  final int firstFlex, secondFlex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxWidth >= minWidth * MediaQuery.textScalerOf(context).scale(16) / 16
        ? Row(
            children: [
              Expanded(flex: firstFlex, child: first),
              const SizedBox(width: 12),
              Expanded(flex: secondFlex, child: second),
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

/// Skipped numbers, each with Put back. Shown only when there are some.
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
        borderRadius: BorderRadius.circular(16),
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
          // A long name wraps instead of being cut, so the whole service is always readable.
          Flexible(child: Paragraph(name, style: Theme.of(context).textTheme.bodyMedium)),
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
            child: Paragraph('$position', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        Text(
          entry.queueLabel,
          style: text.titleMedium?.merge(_numberStyle).copyWith(fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ],
    );
    // The letter is already in the number, so the row needs only the name, never cut.
    final chip = Paragraph(entry.serviceName, style: text.bodyMedium);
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
