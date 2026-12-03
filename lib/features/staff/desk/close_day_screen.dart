import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../data/models/desk.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../widgets/door_panel.dart';
import '../widgets/live_chip.dart';
import '../widgets/reason_dialog.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';

/// Close the day (Fig. 15): the end-of-day clean-up so the reports are right. Shows what will
/// change before it changes: bookings that become no-shows, bookings kept for rescheduling,
/// visits closed as Incomplete, and emergencies that stay open. Refused while someone is served.
class CloseDayScreen extends StatefulWidget {
  const CloseDayScreen({super.key, required this.source});

  final DeskSource source;

  @override
  State<CloseDayScreen> createState() => _CloseDayScreenState();
}

class _CloseDayScreenState extends State<CloseDayScreen> {
  StreamSubscription<void>? _sub;
  CloseDayPreview? _preview;
  bool _busy = false;
  String? _error;
  ({int incomplete, int noShow})? _done;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.source.changes().listen((_) {
      if (!_busy && _done == null) _load();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final preview = await widget.source.closeDayPreview();
      if (mounted) setState(() => _preview = preview);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  Future<void> _close() async {
    final ok = await askConfirm(
      context,
      title: 'Close the day?',
      yes: 'Close the day',
      note: closeNote(_preview?.toNoShow.length ?? 0, _preview?.toIncomplete.length ?? 0),
    );
    if (!ok || !mounted) return;
    final noShow = _preview?.toNoShow.length ?? 0;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final incomplete = await widget.source.closeDay();
      if (mounted) setState(() => _done = (incomplete: incomplete, noShow: noShow));
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final done = _done;
    return StaffPage(
      title: 'Close the day',
      intro: 'End-of-day clean-up so the reports are right.',
      status: LiveChip(sample: widget.source.isSample, reconnecting: false),
      children: done != null
          ? [
              StaffColumns(
                main: [_Closed(incomplete: done.incomplete, noShow: done.noShow)],
              ),
            ]
          : [
              if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 16)],
              if (preview == null && _error == null)
                const Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator()),
              if (preview != null) ...[
                if (preview.blocked) ...[
                  AppNotice('Still being served: ${preview.inService.join(', ')}. Finish them first.'),
                  const SizedBox(height: 16),
                ],
                // What closing changes on the left, what it leaves alone on the right.
                StaffColumns(
                  main: [
                    const _ColumnHeading('Changes when you close'),
                    _Group(
                      key: const ValueKey('group-noshow'),
                      title: 'Will become No-show',
                      note: 'Booked today and never checked in.',
                      rows: [for (final b in preview.toNoShow) _bookingLine(b)],
                    ),
                    _Group(
                      key: const ValueKey('group-incomplete'),
                      title: 'Will become Incomplete',
                      note: 'Still in a queue. Their remaining steps are marked Not served.',
                      rows: [
                        for (final v in preview.toIncomplete)
                          '${v.queueLabel ?? ''} · ${v.patientName} · ${v.serviceName}',
                      ],
                    ),
                  ],
                  side: [
                    const _ColumnHeading('Stays as it is'),
                    _Group(
                      key: const ValueKey('group-reschedule'),
                      title: 'Kept: Please reschedule',
                      note: 'The RHU moved or closed their time, so they keep the booking to rebook. Not no-shows.',
                      rows: [for (final b in preview.keptForReschedule) _bookingLine(b)],
                    ),
                    _Group(
                      key: const ValueKey('group-emergency'),
                      title: 'Stay open: emergencies',
                      note: 'Finish them under Exceptions when the patient is done.',
                      rows: [for (final v in preview.emergencies) '${v.patientName} · ${v.serviceName}'],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: _busy || preview.blocked ? null : _close,
                    icon: const Icon(Icons.nightlight_outlined),
                    label: const Text('Close the day'),
                  ),
                ),
              ],
            ],
    );
  }

  static String _bookingLine(DeskBooking b) =>
      '${b.referenceNo} · ${b.patientName} · ${b.serviceName} · ${Fmt.clock(b.startsAt)}';
}

/// Names one column of groups: what closing changes, or what it leaves alone.
class _ColumnHeading extends StatelessWidget {
  const _ColumnHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      header: true,
      child: Text(label, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
    ),
  );
}

/// One counted group; opens to its rows.
class _Group extends StatelessWidget {
  const _Group({super.key, required this.title, required this.note, required this.rows});

  final String title;
  final String note;
  final List<String> rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
        // Rows line up under the title, past the count.
        childrenPadding: const EdgeInsets.fromLTRB(84, 0, 20, 16),
        expandedAlignment: Alignment.centerLeft,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        leading: SizedBox(
          width: 48,
          child: Text(
            '${rows.length}',
            key: const ValueKey('count'),
            style: text.headlineMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
        title: Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        subtitle: Text(note, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        children: [
          if (rows.isEmpty) Text('None today.', style: text.bodyLarge),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(r, style: text.bodyLarge),
            ),
        ],
      ),
    );
  }
}

class _Closed extends StatelessWidget {
  const _Closed({required this.incomplete, required this.noShow});

  final int incomplete;
  final int noShow;

  @override
  Widget build(BuildContext context) => DoorPanel(
    child: Builder(
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Day closed', style: text.displaySmall),
              const SizedBox(height: 8),
              Text('$incomplete ${incomplete == 1 ? 'visit' : 'visits'} marked Incomplete', style: text.titleLarge),
              Text('$noShow ${noShow == 1 ? 'booking' : 'bookings'} marked No-show', style: text.titleLarge),
            ],
          ),
        );
      },
    ),
  );
}

/// The confirm box: what closing changes, in counts. Nothing in the app reverses it (no database function does),
/// so the desk is told plainly instead of being sent to Corrections.
String closeNote(int noShow, int incomplete) {
  final changes = [
    if (noShow > 0) '$noShow ${noShow == 1 ? 'booking becomes' : 'bookings become'} No-show',
    if (incomplete > 0) '$incomplete ${incomplete == 1 ? 'visit becomes' : 'visits become'} Incomplete',
  ];
  final what = changes.isEmpty ? 'No booking or visit changes.' : '${changes.join(' and ')}.';
  return '$what This cannot be undone, so check the lists first.';
}
