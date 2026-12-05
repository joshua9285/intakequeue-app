import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/session.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show SectionCard, StatusPill;
import '../../../data/models/patient_portal.dart' show rhuToday;
import '../../../data/models/queue_fix.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/queue_fix_source.dart';
import '../widgets/live_chip.dart';
import '../widgets/reason_dialog.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';
import '../../../core/widgets/paragraph.dart';

/// Corrections (Fig. 14): fix a queue mistake on one visit. A skipped or called patient is put
/// back in their original place; a finished step is reopened. Every fix needs a reason and is
/// kept in the visit's history. Admins may look up an earlier day.
class CorrectionsScreen extends StatefulWidget {
  const CorrectionsScreen({super.key, required this.fixes});

  final QueueFixSource fixes;

  @override
  State<CorrectionsScreen> createState() => _CorrectionsScreenState();
}

/// Step status on screen, including the ones the station queue never shows.
String _stepLabel(String status) => switch (status) {
  'pending' => 'Not yet',
  'transferred' => 'Transferred',
  'not_needed' => 'Not needed',
  _ => Fmt.stepStatus(status),
};

class _CorrectionsScreenState extends State<CorrectionsScreen> {
  final _label = TextEditingController();
  StreamSubscription<void>? _sub;

  /// Null means today.
  DateTime? _date;
  String? _searched;
  TodayVisit? _visit;
  List<QueueEvent> _history = const [];
  bool _busy = false;
  String? _error;

  /// The newest history line is highlighted right after a fix.
  bool _justSaved = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.fixes.changes().listen((_) {
      if (_visit != null && !_busy) _reload();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _label.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final label = _label.text.trim().toUpperCase();
    if (label.isEmpty) return;
    setState(() {
      _searched = label;
      _visit = null;
      _history = const [];
      _error = null;
      _justSaved = false;
    });
    await _reload();
  }

  Future<void> _reload() async {
    final label = _searched;
    if (label == null) return;
    setState(() => _busy = true);
    try {
      final visit = await widget.fixes.findVisit(label, date: _date);
      final history = visit == null ? const <QueueEvent>[] : await widget.fixes.history(visit.visitId);
      if (mounted) {
        setState(() {
          _visit = visit;
          _history = history;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate() async {
    final today = rhuToday();
    final day = await showDatePicker(
      context: context,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today,
      initialDate: _date ?? today,
      helpText: 'Day of the visit',
    );
    if (day == null || !mounted) return;
    setState(() => _date = DateUtils.isSameDay(day, today) ? null : day);
    if (_searched != null) await _find();
  }

  Future<void> _fix(VisitStep step, {required bool reopen}) async {
    final reason = await askReason(
      context,
      title: reopen ? 'Reopen this step' : 'Put back in its original place',
      yes: reopen ? 'Reopen' : 'Put back',
      note: reopen
          ? '${step.stationName}: the patient waits there again. Kept in the history.'
          : '${step.stationName}: the patient returns to the place they had in the line. Kept in the history.',
      hint: reopen ? 'For example: blood pressure not recorded' : 'For example: skipped by mistake',
    );
    if (reason == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (reopen) {
        await widget.fixes.reopen(step.entryId, reason);
      } else {
        await widget.fixes.putBack(step.entryId, reason);
      }
      if (mounted) setState(() => _justSaved = true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final admin = SessionScope.of(context).snapshot.role == StaffRole.admin;
    final visit = _visit;
    return StaffPage(
      title: 'Corrections',
      intro: 'Fix a queue mistake. Every correction needs a reason and is kept in the history.',
      status: LiveChip(sample: widget.fixes.isSample, reconnecting: false),
      children: [
        // Left: find the visit and fix its steps. Right: what was changed before, and why.
        StaffColumns(
          side: [if (visit != null) _historyCard(context)],
          waiting: const StaffWaiting(
            icon: Icons.history,
            title: 'History',
            message: 'Find a visit by its queue number. Every change to it, with who made it and why, shows here.',
          ),
          main: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _label,
                    decoration: const InputDecoration(
                      labelText: 'Queue number',
                      hintText: 'A-014',
                      prefixIcon: Icon(Icons.confirmation_number_outlined),
                    ),
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _find(),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _find,
                  icon: const Icon(Icons.search),
                  label: const Text('Find'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Paragraph(
                  _date == null ? "Today's visits" : 'Visits of ${Fmt.date(_date!)}',
                  style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                if (admin)
                  TextButton.icon(
                    onPressed: _busy ? null : _pickDate,
                    icon: const Icon(Icons.calendar_month_outlined, size: 18),
                    label: const Text('Earlier date'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 16)],
            if (visit == null && _searched != null && !_busy && _error == null)
              Paragraph(
                'No visit $_searched ${_date == null ? 'today' : 'on ${Fmt.date(_date!)}'}. Check the number on the slip.',
                style: text.bodyLarge,
              ),
            if (visit != null) _visitCard(context, visit),
          ],
        ),
      ],
    );
  }

  Widget _visitCard(BuildContext context, TodayVisit v) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    return SectionCard(
      title: '${v.queueLabel ?? 'Emergency'} · ${v.patientName}',
      action: StatusPill(v.shownStatus, v.isOpen ? c.inService : c.completed),
      children: [
        Paragraph(v.serviceName, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        for (final s in v.steps)
          Container(
            key: ValueKey('step-${s.entryId}'),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 260),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s.stepOrder}. ${s.stationName}',
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (s.queuedAt != null || s.calledAt != null || s.completedAt != null)
                        Paragraph(
                          [
                            if (s.queuedAt != null) 'in ${Fmt.time(s.queuedAt!)}',
                            if (s.calledAt != null) 'called ${Fmt.time(s.calledAt!)}',
                            if (s.completedAt != null) 'done ${Fmt.time(s.completedAt!)}',
                          ].join(' · '),
                          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(_stepLabel(s.status), c.forStatus(s.status)),
                    if (v.isOpen && s.canPutBack)
                      OutlinedButton(
                        onPressed: _busy ? null : () => _fix(s, reopen: false),
                        child: const Text('Put back in its original place'),
                      ),
                    if (v.isOpen && s.canReopen)
                      OutlinedButton(
                        onPressed: _busy ? null : () => _fix(s, reopen: true),
                        child: const Text('Reopen this step'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (!v.isOpen)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Paragraph('This visit is closed; its steps can no longer be changed.', style: text.bodyMedium),
          ),
      ],
    );
  }

  Widget _historyCard(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SectionCard(
      title: 'History',
      children: [
        if (_history.isEmpty) Paragraph('Nothing changed yet.', style: text.bodyLarge),
        for (final (i, e) in _history.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: i == 0 && _justSaved ? scheme.secondaryContainer : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 84,
                  child: Paragraph(
                    Fmt.time(e.at),
                    style: text.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Paragraph(
                        [
                          ?e.stationName,
                          '${_stepLabel(e.toStatus)}${e.fromStatus == null ? '' : ' (was ${_stepLabel(e.fromStatus!).toLowerCase()})'}',
                        ].join(' · '),
                        style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (e.reason != null && e.reason!.isNotEmpty) Paragraph(e.reason!, style: text.bodyLarge),
                      if (e.actorName != null && e.actorName!.isNotEmpty)
                        Paragraph(e.actorName!, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
