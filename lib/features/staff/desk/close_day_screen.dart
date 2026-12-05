import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../data/models/desk.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../widgets/live_chip.dart';
import '../widgets/reason_dialog.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';
import 'day_closed_panel.dart';
import '../../../core/widgets/paragraph.dart';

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
  DeskCounts? _counts;
  bool _busy = false;
  String? _error;
  DayClosedPanel? _done;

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
    // Only for the numbers at the top: the day can be closed without them.
    try {
      final counts = await widget.source.todaysCounts();
      if (mounted) setState(() => _counts = counts);
    } on Object {
      if (mounted) setState(() => _counts = null);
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
    final kept = _preview?.keptForReschedule.length ?? 0;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final incomplete = await widget.source.closeDay();
      if (!mounted) return;
      setState(
        () => _done = DayClosedPanel(
          closedAt: DateTime.now(),
          completed: _counts?.completed,
          incomplete: incomplete,
          noShow: noShow,
          kept: kept,
        ),
      );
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
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    return StaffPage(
      title: 'Close the day',
      intro: 'End-of-day clean-up so the reports are right.',
      status: LiveChip(sample: widget.source.isSample, reconnecting: false),
      bandChildren: [if (done == null && _counts != null) _DaySoFar(_counts!)],
      children: done != null
          ? [
              StaffColumns(main: [done]),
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
                      icon: Icons.event_busy_outlined,
                      color: colors.called,
                      title: 'Will become No-show',
                      note: 'Booked today and never checked in.',
                      rows: [for (final b in preview.toNoShow) _bookingRow(b)],
                    ),
                    _Group(
                      key: const ValueKey('group-incomplete'),
                      icon: Icons.hourglass_bottom,
                      color: colors.skipped,
                      title: 'Will become Incomplete',
                      note: 'Still in a queue. Their remaining steps are marked Not served.',
                      rows: [for (final v in preview.toIncomplete) (v.queueLabel, v.patientName, v.serviceName)],
                    ),
                  ],
                  side: [
                    const _ColumnHeading('Stays as it is'),
                    _Group(
                      key: const ValueKey('group-reschedule'),
                      icon: Icons.update,
                      color: scheme.secondary,
                      title: 'Kept: Please reschedule',
                      note: 'The RHU moved or closed their time, so they keep the booking to rebook. Not no-shows.',
                      rows: [for (final b in preview.keptForReschedule) _bookingRow(b)],
                    ),
                    _Group(
                      key: const ValueKey('group-emergency'),
                      icon: Icons.emergency_outlined,
                      color: scheme.secondary,
                      title: 'Stay open: emergencies',
                      note: 'Finish them under Exceptions when the patient is done.',
                      rows: [for (final v in preview.emergencies) (null, v.patientName, v.serviceName)],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _CloseBar(preview: preview, onClose: _busy || preview.blocked ? null : _close),
              ],
            ],
    );
  }

  static _Row _bookingRow(DeskBooking b) =>
      (b.referenceNo, b.patientName, '${b.serviceName} · ${Fmt.clock(b.startsAt)}');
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
      child: Text(label, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
    ),
  );
}

/// The day in numbers and a bar: how much of it is finished before it is closed.
class _DaySoFar extends StatelessWidget {
  const _DaySoFar(this.counts);

  final DeskCounts counts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget number(int n, String label) => Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$n ',
            style: text.headlineMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          TextSpan(text: label, style: text.bodyLarge),
        ],
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: StaffColumns.maxWidth),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 32,
            runSpacing: 4,
            children: [
              number(counts.checkedIn, 'checked in today'),
              number(counts.completed, 'completed'),
              number(counts.waiting, 'still in line'),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: counts.checkedIn == 0 ? 0 : (counts.completed / counts.checkedIn).clamp(0, 1),
              minHeight: 12,
              color: scheme.primary,
              backgroundColor: scheme.surfaceContainerLow,
              semanticsLabel: 'Visits completed today',
            ),
          ),
        ],
      ),
    );
  }
}

/// The last step: what closing does, in one sentence, beside the button.
class _CloseBar extends StatelessWidget {
  const _CloseBar({required this.preview, required this.onClose});

  final CloseDayPreview preview;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: StaffColumns.maxWidth),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.primary.withValues(alpha: .6)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 24,
          runSpacing: 12,
          children: [
            Text(
              preview.blocked
                  ? 'The day can close when nobody is being served.'
                  : closeChanges(preview.toNoShow.length, preview.toIncomplete.length),
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            FilledButton.icon(
              onPressed: onClose,
              icon: const Icon(Icons.nightlight_outlined),
              label: const Text('Close the day'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Number or reference (null for an emergency), patient, and the service with its time.
typedef _Row = (String?, String, String);

/// One counted group with its rows.
class _Group extends StatefulWidget {
  const _Group({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.note,
    required this.rows,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String note;
  final List<_Row> rows;

  @override
  State<_Group> createState() => _GroupState();
}

class _GroupState extends State<_Group> {
  /// A longer list opens with a button, so the page stays short.
  static const _short = 6;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final rows = widget.rows;
    final tone = rows.isEmpty ? scheme.onSurfaceVariant : widget.color;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 64),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: rows.isEmpty ? .06 : .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ExcludeSemantics(child: Icon(widget.icon, size: 22, color: tone)),
                      Text(
                        '${rows.length}',
                        key: const ValueKey('count'),
                        style: text.headlineSmall?.copyWith(
                          color: rows.isEmpty ? scheme.onSurfaceVariant : scheme.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      Paragraph(
                        rows.isEmpty ? 'None today.' : widget.note,
                        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            for (final (number, name, service) in _all ? rows : rows.take(_short)) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (number != null) _Ticket(number),
                  Paragraph(name, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                  Paragraph(service, style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ],
            if (rows.length > _short)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _all = !_all),
                  child: Text(_all ? 'Show fewer' : 'Show all ${rows.length}'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A queue number or reference, like the number on a ticket.
class _Ticket extends StatelessWidget {
  const _Ticket(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(8)),
      child: Paragraph(
        label,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: scheme.onSecondaryContainer,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// What closing changes, in counts.
String closeChanges(int noShow, int incomplete) {
  final changes = [
    if (noShow > 0) '$noShow ${noShow == 1 ? 'booking becomes' : 'bookings become'} No-show',
    if (incomplete > 0) '$incomplete ${incomplete == 1 ? 'visit becomes' : 'visits become'} Incomplete',
  ];
  return changes.isEmpty ? 'No booking or visit changes.' : '${changes.join(' and ')}.';
}

/// The confirm box. Nothing in the app reverses closing (no database function does),
/// so the desk is told plainly instead of being sent to Corrections.
String closeNote(int noShow, int incomplete) =>
    '${closeChanges(noShow, incomplete)} This cannot be undone, so check the lists first.';
