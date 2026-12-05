import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/session.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show SectionCard, StatusPill;
import '../../../data/models/desk.dart';
import '../../../data/models/queue_fix.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../../../data/repositories/queue_fix_source.dart';
import '../../../data/repositories/station_queue_source.dart';
import '../widgets/live_chip.dart';
import '../widgets/patient_finder.dart';
import '../widgets/patient_form.dart';
import '../widgets/reason_dialog.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';
import '../../../core/widgets/paragraph.dart';

/// Exceptions (Fig. 11): what falls outside the normal flow. An emergency served at once,
/// a patient who went home, and disruptions such as an earthquake, a typhoon or a power outage.
/// Each needs a reason, kept in the history. Emergencies and whole-RHU disruptions are for the
/// desk and admin; health workers see their own stations only.
class ExceptionsScreen extends StatelessWidget {
  const ExceptionsScreen({super.key, required this.fixes, required this.desk, required this.stations});

  final QueueFixSource fixes;
  final DeskSource desk;
  final StationQueueSource stations;

  @override
  Widget build(BuildContext context) {
    final deskTeam = SessionScope.of(context).snapshot.role != StaffRole.healthWorker;
    return StaffPage(
      title: 'Exceptions',
      intro: 'Situations outside the normal flow. Each needs a reason.',
      status: LiveChip(sample: fixes.isSample, reconnecting: false),
      children: [
        // The desk team: Emergency (the longest form) on the left, the other two on the right.
        // A health worker has no Emergency: one section on each side.
        StaffColumns(
          main: [
            if (deskTeam)
              _EmergencySection(fixes: fixes, desk: desk, stations: stations)
            else
              _LeftSection(fixes: fixes),
          ],
          side: [
            if (deskTeam) _LeftSection(fixes: fixes),
            _DisruptionSection(fixes: fixes, stations: stations, wholeRhu: deskTeam),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ Emergency

class _EmergencySection extends StatefulWidget {
  const _EmergencySection({required this.fixes, required this.desk, required this.stations});

  final QueueFixSource fixes;
  final DeskSource desk;
  final StationQueueSource stations;

  @override
  State<_EmergencySection> createState() => _EmergencySectionState();
}

class _EmergencySectionState extends State<_EmergencySection> {
  final _minutes = TextEditingController();
  final _form = GlobalKey<FormState>();
  StreamSubscription<void>? _sub;

  List<TodayVisit> _open = const [];
  List<DeskService> _services = const [];
  List<QueueStation> _stations = const [];

  DeskPatient? _patient;
  bool _newPatient = false;
  String? _serviceId;
  String? _stationId;
  bool _busy = false;
  String? _error;
  String? _done;

  /// Remounts the finder after a recording, so it starts empty.
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.fixes.changes().listen((_) => _loadOpen());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final services = await widget.desk.services();
      final stations = await widget.stations.stations();
      if (mounted) {
        setState(() {
          _services = services;
          _stations = stations;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
    await _loadOpen();
  }

  Future<void> _loadOpen() async {
    try {
      final open = await widget.fixes.openEmergencies();
      if (mounted) setState(() => _open = open);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  Future<void> _record() async {
    final patient = _patient, service = _serviceId;
    if (_busy || patient == null || service == null) return;
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    try {
      await widget.fixes.recordEmergency(
        patientId: patient.id,
        serviceId: service,
        stationId: _stationId,
        expectedMinutes: int.tryParse(_minutes.text.trim()),
      );
      if (!mounted) return;
      setState(() {
        _done = '${patient.fullName} is served at once, without a queue number.';
        _patient = null;
        _serviceId = null;
        _stationId = null;
        _minutes.clear();
        _round++;
      });
      await _loadOpen();
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish(TodayVisit v) async {
    final reason = await askReason(
      context,
      title: 'Emergency finished',
      yes: 'Finish',
      note: '${v.patientName}: the visit is closed as completed.',
      hint: 'For example: treated and sent home',
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.fixes.finishEmergency(v.visitId, reason);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
      await _loadOpen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final patient = _patient;
    return SectionCard(
      title: 'Emergency',
      children: [
        Paragraph(
          'Served at once, before the line, without a queue number. '
          'Add the minutes the staff will be busy so the patients behind are told their times may move.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        for (final v in _open) ...[
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(v.patientName, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      Paragraph(
                        [v.serviceName, if (v.arrivedAt != null) 'since ${Fmt.time(v.arrivedAt!)}'].join(' · '),
                        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusPill('Being attended', c.inService),
                      OutlinedButton(
                        onPressed: _busy ? null : () => _finish(v),
                        child: const Text('Emergency finished'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        const Divider(height: 36),
        Text('Record an emergency', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        if (patient != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${patient.lastName}, ${patient.firstName} · ${patient.patientNo}',
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton(onPressed: () => setState(() => _patient = null), child: const Text('Change')),
            ],
          )
        else if (_newPatient) ...[
          PatientForm(
            source: widget.desk,
            onSaved: (p) => setState(() {
              _patient = p;
              _newPatient = false;
            }),
            onUseExisting: (p) => setState(() {
              _patient = p;
              _newPatient = false;
              _done = null;
            }),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _newPatient = false),
              child: const Text('Back to search'),
            ),
          ),
        ] else
          PatientFinder(
            key: ValueKey('finder-$_round'),
            source: widget.desk,
            onPick: (p) => setState(() {
              _patient = p;
              _done = null;
            }),
            onNew: () => setState(() => _newPatient = true),
          ),
        if (patient != null) ...[
          const SizedBox(height: 16),
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDropdown<String>(
                  label: 'Service',
                  value: _serviceId,
                  items: [for (final s in _services) (s.serviceId, s.name)],
                  onChanged: (v) => setState(() => _serviceId = v),
                ),
                const SizedBox(height: 12),
                AppDropdown<String>(
                  label: 'Station (optional)',
                  value: _stationId,
                  items: [for (final s in _stations) (s.stationId, '${s.stepOrder}. ${s.name}')],
                  onChanged: (v) => setState(() => _stationId = v),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _minutes,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Minutes the staff will be busy (optional)',
                    suffixText: 'min',
                  ),
                  validator: minutesOrNull,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _busy || _serviceId == null ? null : _record,
              icon: const Icon(Icons.emergency_outlined),
              label: const Text('Record emergency'),
            ),
          ),
        ],
        if (_done != null) ...[const SizedBox(height: 12), _Done(_done!)],
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!)],
      ],
    );
  }
}

/// A short confirmation after a save.
class _Done extends StatelessWidget {
  const _Done(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(Icons.check_circle_outline, color: c.completed)),
          const SizedBox(width: 10),
          Expanded(child: Paragraph(message, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ Patient left

class _LeftSection extends StatefulWidget {
  const _LeftSection({required this.fixes});

  final QueueFixSource fixes;

  @override
  State<_LeftSection> createState() => _LeftSectionState();
}

class _LeftSectionState extends State<_LeftSection> {
  final _label = TextEditingController();
  final _reason = TextEditingController();
  final _form = GlobalKey<FormState>();
  TodayVisit? _visit;
  String? _searched;
  bool _busy = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    _label.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final label = _label.text.trim().toUpperCase();
    if (label.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _done = null;
      _visit = null;
      _searched = label;
    });
    try {
      final visit = await widget.fixes.findVisit(label);
      if (mounted) setState(() => _visit = visit);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markLeft() async {
    final visit = _visit;
    if (_busy || visit == null || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.fixes.markLeft(visit.visitId, _reason.text);
      if (!mounted) return;
      setState(() {
        _done = '${visit.queueLabel} marked as left. Their remaining steps are cancelled.';
        _visit = null;
        _searched = null;
        _label.clear();
        _reason.clear();
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final visit = _visit;
    final current = visit?.steps
        .where((s) => const {'waiting', 'called', 'in_service', 'skipped'}.contains(s.status))
        .firstOrNull;
    return SectionCard(
      title: 'Patient left',
      children: [
        Paragraph(
          'For a patient who went home before finishing.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _label,
                decoration: const InputDecoration(labelText: 'Queue number', hintText: 'A-014'),
                textCapitalization: TextCapitalization.characters,
                onSubmitted: (_) => _find(),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(onPressed: _busy ? null : _find, child: const Text('Find')),
          ],
        ),
        if (visit == null && _searched != null && !_busy && _error == null) ...[
          const SizedBox(height: 12),
          Paragraph('No visit $_searched today.', style: text.bodyLarge),
        ],
        if (visit != null) ...[
          const SizedBox(height: 16),
          Text(visit.patientName, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          Paragraph(
            [visit.serviceName, if (current != null) 'now at ${current.stationName}', visit.shownStatus].join(' · '),
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (visit.isOpen) ...[
            const SizedBox(height: 16),
            Form(
              key: _form,
              child: TextFormField(
                controller: _reason,
                decoration: const InputDecoration(labelText: 'Reason', hintText: 'For example: went home, felt better'),
                validator: requiredReason,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(onPressed: _busy ? null : _markLeft, child: const Text('Mark as left')),
                Paragraph('Their remaining steps are cancelled.', style: text.bodyMedium),
              ],
            ),
          ] else ...[
            const SizedBox(height: 8),
            Paragraph('This visit is already closed.', style: text.bodyLarge),
          ],
        ],
        if (_done != null) ...[const SizedBox(height: 12), _Done(_done!)],
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!)],
      ],
    );
  }
}

// ------------------------------------------------------------------ Disruptions

class _DisruptionSection extends StatefulWidget {
  const _DisruptionSection({required this.fixes, required this.stations, required this.wholeRhu});

  final QueueFixSource fixes;
  final StationQueueSource stations;

  /// Desk and admin may stop the whole RHU; health workers their own stations.
  final bool wholeRhu;

  @override
  State<_DisruptionSection> createState() => _DisruptionSectionState();
}

class _DisruptionSectionState extends State<_DisruptionSection> {
  StreamSubscription<void>? _sub;
  List<Disruption>? _open;
  List<QueueStation> _where = const [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStations();
    _load();
    _sub = widget.fixes.changes().listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _loadStations() async {
    try {
      final all = await widget.stations.stations();
      final mine = widget.wholeRhu ? null : await widget.stations.myStationIds();
      if (mounted) {
        setState(
          () => _where = [
            for (final s in all)
              if (mine == null || mine.contains(s.stationId)) s,
          ],
        );
      }
    } on Object {
      // Without the list, only the whole RHU can be chosen (desk and admin).
    }
  }

  Future<void> _load() async {
    try {
      final open = await widget.fixes.openDisruptions();
      if (mounted) setState(() => _open = open);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  Future<void> _start() async {
    final input = await showDialog<_NewDisruption>(
      context: context,
      builder: (_) => _StartDialog(stations: _where, wholeRhu: widget.wholeRhu),
    );
    if (input == null || !mounted) return;
    await _run(
      () => widget.fixes.startDisruption(
        kind: input.kind,
        message: input.message,
        stationId: input.stationId,
        stopCalls: input.stopCalls,
        expectedMinutes: input.minutes,
      ),
    );
  }

  Future<void> _estimate(Disruption d) async {
    final minutes = await askMinutes(context, title: 'Change estimate', note: '${d.kindLabel} · ${d.where}');
    if (minutes == null || !mounted) return;
    await _run(() => widget.fixes.changeEstimate(d.id, minutes));
  }

  Future<void> _end(Disruption d) async {
    final ok = await askConfirm(
      context,
      title: 'End disruption',
      yes: 'End disruption',
      note: '${d.kindLabel} · ${d.where}. Calling starts again and the display stops showing the message.',
    );
    if (!ok || !mounted) return;
    await _run(() => widget.fixes.endDisruption(d.id));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final open = _open;
    return SectionCard(
      title: 'Disruptions',
      action: FilledButton.icon(
        onPressed: _busy || (!widget.wholeRhu && _where.isEmpty) ? null : _start,
        icon: const Icon(Icons.warning_amber_outlined),
        label: const Text('Start disruption'),
      ),
      children: [
        Paragraph(
          'Earthquake, typhoon, power outage, staff called away: anything that stops or slows the queue.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        if (open == null)
          const Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator())
        else if (open.isEmpty)
          Paragraph('No disruption now.', style: text.bodyLarge)
        else
          for (final d in open) _DisruptionRow(d: d, busy: _busy, onEstimate: _estimate, onEnd: _end),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!)],
        const Divider(height: 32),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Paragraph('To pause one station, use Station queues.', style: text.bodyMedium),
            TextButton(
              onPressed: () => GoRouter.maybeOf(context)?.go(Routes.staff),
              child: const Text('Open Station queues'),
            ),
          ],
        ),
      ],
    );
  }
}

class _DisruptionRow extends StatelessWidget {
  const _DisruptionRow({required this.d, required this.busy, required this.onEstimate, required this.onEnd});

  final Disruption d;
  final bool busy;
  final ValueChanged<Disruption> onEstimate;
  final ValueChanged<Disruption> onEnd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final when = [
      'since ${Fmt.time(d.startsAt)}',
      if (d.expectedEndAt != null) 'until about ${Fmt.time(d.expectedEndAt!)}',
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(d.kindLabel, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                Text(d.where, style: text.titleMedium),
                if (d.blocksCalls) StatusPill('Calling stopped', c.called),
              ],
            ),
            const SizedBox(height: 4),
            Paragraph(when, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 6),
            Paragraph('Display: ${d.publicMessage}', style: text.bodyMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton(onPressed: busy ? null : () => onEstimate(d), child: const Text('Change estimate')),
                OutlinedButton(onPressed: busy ? null : () => onEnd(d), child: const Text('End')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

typedef _NewDisruption = ({String kind, String message, String? stationId, bool stopCalls, int? minutes});

/// Start disruption: what happened, where, the message for the public display, and how long.
class _StartDialog extends StatefulWidget {
  const _StartDialog({required this.stations, required this.wholeRhu});

  final List<QueueStation> stations;
  final bool wholeRhu;

  @override
  State<_StartDialog> createState() => _StartDialogState();
}

class _StartDialogState extends State<_StartDialog> {
  final _form = GlobalKey<FormState>();
  final _message = TextEditingController();
  final _minutes = TextEditingController();
  String? _kind;
  String? _stationId;
  bool _stopCalls = true;

  /// Staff typed their own message: a new kind no longer replaces it.
  bool _ownMessage = false;

  @override
  void initState() {
    super.initState();
    if (!widget.wholeRhu && widget.stations.isNotEmpty) _stationId = widget.stations.first.stationId;
  }

  @override
  void dispose() {
    _message.dispose();
    _minutes.dispose();
    super.dispose();
  }

  void _pickKind(String kind) => setState(() {
    _kind = kind;
    if (!_ownMessage) _message.text = Disruption.messageFor(kind);
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: const Text('Start disruption'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('What happened', style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final MapEntry(key: code, value: label) in Disruption.kinds.entries)
                      ChoiceChip(label: Text(label), selected: _kind == code, onSelected: (_) => _pickKind(code)),
                  ],
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  initialValue: _stationId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Where'),
                  items: [
                    if (widget.wholeRhu) const DropdownMenuItem<String?>(child: Text('Whole RHU')),
                    for (final s in widget.stations)
                      DropdownMenuItem<String?>(value: s.stationId, child: Text('${s.stepOrder}. ${s.name}')),
                  ],
                  onChanged: (v) => setState(() => _stationId = v),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _message,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Message on the public display'),
                  onChanged: (_) => _ownMessage = true,
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Type the message patients will see' : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Stop calling'),
                  subtitle: const Text('No one is called until the disruption ends'),
                  value: _stopCalls,
                  onChanged: (v) => setState(() => _stopCalls = v),
                ),
                TextFormField(
                  controller: _minutes,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Expected minutes (optional)', suffixText: 'min'),
                  validator: minutesOrNull,
                ),
                const SizedBox(height: 16),
                Paragraph(
                  'Bookings move later on their own. Bookings pushed past closing time are marked Please reschedule, '
                  'so they do not become no-shows.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
        FilledButton(
          onPressed: _kind == null
              ? null
              : () {
                  if (!_form.currentState!.validate()) return;
                  Navigator.pop<_NewDisruption>(context, (
                    kind: _kind!,
                    message: _message.text.trim(),
                    stationId: _stationId,
                    stopCalls: _stopCalls,
                    minutes: int.tryParse(_minutes.text.trim()),
                  ));
                },
          child: const Text('Start'),
        ),
      ],
    );
  }
}
