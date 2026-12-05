import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/session.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show PageBanner, SectionCard, StatusPill;
import '../../../data/models/service_record.dart';
import '../../../data/models/staff_role.dart';
import '../../../data/models/station_queue.dart' show QueueActionException;
import '../../../data/repositories/service_record_source.dart';
import '../widgets/live_chip.dart';
import '../widgets/reason_dialog.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';
import 'station_forms.dart';
import '../../../core/widgets/paragraph.dart';

/// Serving a patient (Fig. 12). Owner: Mark Joshua B. Cajayon.
///
/// Opened from the station queue ("Open record"). The station records its own part:
/// vital signs, the PhilHealth check, the diagnosis category at Consultation, or medicine given at
/// Pharmacy. Then staff finish the station and the same queue number moves on. A service can be
/// added, and at Consultation the patient can be referred elsewhere. Not a full treatment record:
/// no prescriptions and no free-text notes.
class ServiceScreen extends StatefulWidget {
  const ServiceScreen({super.key, required this.source, required this.stationId, required this.visitId});

  final ServiceRecordSource source;
  final String stationId;

  /// From the address, so it may be anything.
  final String visitId;

  @override
  State<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends State<ServiceScreen> {
  ServiceRecord? _record;
  List<DiagnosisCategory> _categories = const [];
  String? _error;
  bool _busy = false;

  /// True while the form holds values that are not saved yet.
  bool _dirty = false;

  int? get _visitId => int.tryParse(widget.visitId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ServiceScreen old) {
    super.didUpdateWidget(old);
    if (old.visitId != widget.visitId || old.stationId != widget.stationId) _load();
  }

  Future<void> _load() async {
    final id = _visitId;
    if (id == null) {
      setState(() => _error = 'This address does not name a visit. Open the patient from the station queue.');
      return;
    }
    try {
      final record = await widget.source.record(id, widget.stationId);
      final categories = record.visit.stationKind == StationKind.consultation && _categories.isEmpty
          ? await widget.source.diagnosisCategories()
          : _categories;
      if (!mounted) return;
      setState(() {
        _record = record;
        _categories = categories;
        _error = null;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  // ---------------------------------------------------------------- who may do what

  SessionSnapshot get _session => SessionScope.of(context).snapshot;

  /// Assigned health staff record clinical values (row level security). Front desk and admin do not.
  bool get _canRecord =>
      _session.role == StaffRole.healthWorker && (_session.staff?.stationIds.contains(widget.stationId) ?? false);

  bool get _canDiagnose => _canRecord && (_session.staff?.canEnterDiagnosis ?? false);

  /// Finish and add a service: the station's health staff, the front desk and admin (as in the queue).
  bool get _canAct => _session.role != StaffRole.healthWorker || _canRecord;

  // ---------------------------------------------------------------- actions

  void _toast(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _backToQueue() => context.go(Routes.station(widget.stationId));

  /// Runs one route action. A refusal from the database is shown in plain words, never swallowed.
  Future<bool> _act(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action();
      return true;
    } on Object catch (e) {
      if (mounted) _toast(QueueActionException.unexpected(e).message);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(Future<void> Function() write) async {
    await write();
    await _load();
  }

  Future<void> _finish(ServiceVisit visit, RouteStep step) async {
    if (_dirty &&
        !await askConfirm(
          context,
          title: 'Finish without saving?',
          yes: 'Finish anyway',
          note: 'The form has values that are not saved. They will be lost.',
        )) {
      return;
    }
    final label = visit.queueLabel ?? 'The patient';
    if (await _act(() => widget.source.finishStep(step.entryId))) {
      if (!mounted) return;
      _toast('$label: ${visit.stationName} finished');
      _backToQueue();
    } else {
      await _load();
    }
  }

  Future<void> _addService(ServiceVisit visit) async {
    final options = (await _tryLoad(widget.source.services))
        ?.where((o) => !visit.services.any((s) => s.serviceId == o.serviceId))
        .toList();
    if (options == null || !mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => _AddServiceDialog(options: options),
    );
    if (choice == null || !mounted) return;
    final before = visit.route.length;
    final name = options.firstWhere((o) => o.serviceId == choice).name;
    if (await _act(() => widget.source.addService(visit.visitId, choice))) {
      await _load();
      final added = (_record?.visit.route.length ?? before) - before;
      if (mounted) {
        _toast(
          added > 0
              ? '$name added. Its stations joined the route, same queue number.'
              : '$name added. Its stations are already on the route.',
        );
      }
    }
  }

  Future<void> _refer(ServiceVisit visit) async {
    final r = await showDialog<({String facility, String reason})>(
      context: context,
      builder: (c) => const _ReferDialog(),
    );
    if (r == null || !mounted) return;
    if (await _act(() => widget.source.refer(visit.visitId, facility: r.facility, reason: r.reason))) {
      if (!mounted) return;
      _toast('${visit.queueLabel ?? 'The patient'} referred to ${r.facility}. The visit ends here.');
      _backToQueue();
    }
  }

  Future<T?> _tryLoad<T>(Future<T> Function() load) async {
    try {
      return await load();
    } on Object catch (e) {
      if (mounted) _toast(QueueActionException.unexpected(e).message);
      return null;
    }
  }

  // ---------------------------------------------------------------- page

  @override
  Widget build(BuildContext context) {
    final record = _record;
    if (record == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : _Failed(message: _error!, onRetry: _visitId == null ? null : _load, onBack: _backToQueue);
    }
    final visit = record.visit;
    final open = visit.isActive;
    return StaffPage(
      title: 'Serving a patient',
      intro: 'Record what was done at ${visit.stationName}, then finish the station. The queue number stays the same.',
      status: LiveChip(sample: widget.source.isSample, reconnecting: _error != null),
      bandChildren: [_PatientHeader(visit: visit, onBack: _backToQueue)],
      children: [
        if (!open)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: PageBanner(
              'This visit is ${_visitStatus(visit.status)}. Nothing more can be recorded here.',
              icon: Icons.lock_outline,
            ),
          ),
        StaffColumns(
          main: [_stationForm(record, enabled: open)],
          side: [
            _RouteCard(visit: visit),
            _ActionsCard(
              visit: visit,
              busy: _busy,
              canAct: _canAct && open,
              canRefer: _canDiagnose && open && visit.stationKind == StationKind.consultation,
              onFinish: (step) => _finish(visit, step),
              onAddService: () => _addService(visit),
              onRefer: () => _refer(visit),
            ),
          ],
        ),
      ],
    );
  }

  /// This station's form, or why there is none.
  Widget _stationForm(ServiceRecord record, {required bool enabled}) {
    final visit = record.visit;
    final kind = visit.stationKind;
    void dirty(bool d) => _dirty = d;
    // One form per visit and station, so a reload keeps what is typed.
    final key = ValueKey('${visit.visitId}-${visit.stationId}');
    if (!_canRecord) {
      return _NoForm(
        _session.role == StaffRole.healthWorker
            ? 'View only. You are not assigned to ${visit.stationName}, so you cannot record here.'
            : 'Clinical records are entered by the health staff of this station. '
                  'The front desk and admin do not see them, but can finish the station or add a service.',
      );
    }
    return switch (kind) {
      StationKind.vitalSigns => VitalsForm(
        key: key,
        saved: record.vitals,
        enabled: enabled,
        onDirty: dirty,
        onSave: (v, reason) => _save(() => widget.source.saveVitals(visit.visitId, v, correctionReason: reason)),
      ),
      StationKind.assessment => AssessmentForm(
        key: key,
        saved: record.assessment,
        enabled: enabled,
        onDirty: dirty,
        onSave: (v, reason) => _save(() => widget.source.saveAssessment(visit.visitId, v, correctionReason: reason)),
      ),
      StationKind.consultation when !_canDiagnose => const _NoForm(
        'Only health professionals allowed to diagnose record the consultation. '
        'Ask the RHU admin to allow it on your account.',
      ),
      StationKind.consultation => ConsultationForm(
        key: key,
        saved: record.consultation,
        categories: _categories,
        requiresDiagnosis: visit.requiresDiagnosis,
        enabled: enabled,
        onDirty: dirty,
        onSave: (v, reason) => _save(() => widget.source.saveConsultation(visit.visitId, v, correctionReason: reason)),
      ),
      StationKind.pharmacy => PharmacyForm(
        key: key,
        saved: record.medicineGiven,
        enabled: enabled,
        onDirty: dirty,
        onSave: (v, reason) => _save(() => widget.source.saveMedicineGiven(visit.visitId, v, correctionReason: reason)),
      ),
      null => const _NoForm('This station has nothing to record. Finish it when the patient is done.'),
    };
  }
}

String _visitStatus(String status) => switch (status) {
  'completed' => 'completed',
  'referred' => 'referred elsewhere',
  'left' => 'closed: the patient left',
  'incomplete' => 'closed as incomplete',
  'cancelled' => 'cancelled',
  _ => 'closed',
};

String _sexLabel(String? sex) => switch (sex) {
  // Database `sex` is M or F.
  'M' || 'male' => 'Male',
  'F' || 'female' => 'Female',
  null => '',
  _ => sex[0].toUpperCase() + sex.substring(1),
};

// ------------------------------------------------------------------ band

/// The patient, as in the queue's current-patient card: number first, then who they are.
class _PatientHeader extends StatelessWidget {
  const _PatientHeader({required this.visit, required this.onBack});

  final ServiceVisit visit;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final facts = [
      if (visit.ageYears != null) '${visit.ageYears} y',
      if (_sexLabel(visit.sex).isNotEmpty) _sexLabel(visit.sex),
      ?visit.barangay,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 24,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(visit.queueLabel ?? 'No number', style: text.displayMedium?.copyWith(height: 1.1)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  visit.patientName ?? 'Name not available',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (facts.isNotEmpty) Paragraph(facts.join(' · '), style: text.bodyLarge),
              ],
            ),
            if (visit.priorityLabel != null) StatusPill('Priority: ${visit.priorityLabel}', c.priority),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          visit.services.isEmpty ? 'Service not set' : visit.services.map((s) => s.name).join(' + '),
          style: text.titleMedium,
        ),
        const SizedBox(height: 4),
        Paragraph('Check the number and name privately. Never call out the name.', style: text.bodySmall),
        const SizedBox(height: 12),
        TextButton.icon(
          // Flush with the text above it.
          style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12)),
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back),
          label: Text('Back to the ${visit.stationName} queue'),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ right column

/// Every station of the visit in order, with where the patient is now.
class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.visit});

  final ServiceVisit visit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    (String, Color) look(String status) => switch (status) {
      'waiting' => ('Waiting', c.waiting),
      'called' => ('Called', c.called),
      'in_service' => ('Being served', c.inService),
      'completed' => ('Done', c.completed),
      'skipped' => ('Skipped', c.skipped),
      'transferred' => ('Moved', scheme.outline),
      'not_needed' => ('Not needed', scheme.outline),
      'cancelled' => ('Cancelled', scheme.outline),
      _ => ('Later', scheme.outline),
    };
    return SectionCard(
      title: 'Route',
      children: [
        for (final step in visit.route)
          Padding(
            key: ValueKey('step-${step.entryId}'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${step.stepOrder}. ${step.stationName}',
                        style: text.titleMedium?.copyWith(
                          fontWeight: step.stationId == visit.stationId ? FontWeight.w700 : null,
                        ),
                      ),
                      if (step.stationId == visit.stationId)
                        Paragraph('This station', style: text.bodySmall)
                      else if (step.statusReason != null && step.status != 'completed')
                        Paragraph(step.statusReason!, style: text.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                StatusPill(look(step.status).$1, look(step.status).$2),
              ],
            ),
          ),
        if (visit.route.isEmpty) Paragraph('No stations yet.', style: text.bodyLarge),
      ],
    );
  }
}

/// Finish this station, add a service, refer elsewhere.
class _ActionsCard extends StatelessWidget {
  const _ActionsCard({
    required this.visit,
    required this.busy,
    required this.canAct,
    required this.canRefer,
    required this.onFinish,
    required this.onAddService,
    required this.onRefer,
  });

  final ServiceVisit visit;
  final bool busy;
  final bool canAct;
  final bool canRefer;
  final ValueChanged<RouteStep> onFinish;
  final VoidCallback onAddService;
  final VoidCallback onRefer;

  /// Where the number goes on Finish: the first later station still to do.
  String _next() {
    final here = visit.servingHere;
    final later = visit.route.where((s) => s.status == 'pending' && (here == null || s.entryId != here.entryId));
    if (later.isEmpty) return 'This is the last station: finishing completes the visit.';
    return 'Next: ${later.first.stationName}, with the same queue number.';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final step = visit.servingHere;
    final String note;
    if (!visit.isActive) {
      note = 'The visit is closed.';
    } else if (step != null) {
      note = _next();
    } else if (visit.calledHere != null) {
      note = 'Called but not started. Press "Patient is here: start service" in the queue first.';
    } else {
      note = 'This patient is not being served at ${visit.stationName} now.';
    }
    return SectionCard(
      title: 'When you are done',
      children: [
        Paragraph(note, style: text.bodyLarge),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: canAct && step != null && !busy ? () => onFinish(step) : null,
              child: const Text('Finish this station'),
            ),
            OutlinedButton(onPressed: canAct && !busy ? onAddService : null, child: const Text('Add another service')),
            if (canRefer) TextButton(onPressed: busy ? null : onRefer, child: const Text('Refer elsewhere')),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ dialogs

class _AddServiceDialog extends StatefulWidget {
  const _AddServiceDialog({required this.options});

  final List<ServiceOption> options;

  @override
  State<_AddServiceDialog> createState() => _AddServiceDialogState();
}

class _AddServiceDialogState extends State<_AddServiceDialog> {
  final _form = GlobalKey<FormState>();
  String? _service;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add another service'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Its stations join the route. The patient keeps the same queue number.'),
            const SizedBox(height: 16),
            if (widget.options.isEmpty)
              const AppNotice('Every active service is already in this visit.')
            else
              AppDropdown<String>(
                label: 'Service',
                value: _service,
                items: [for (final o in widget.options) (o.serviceId, '${o.letter} · ${o.name}')],
                onChanged: (v) => setState(() => _service = v),
                validator: (v) => v == null ? 'Choose the service' : null,
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
      if (widget.options.isNotEmpty)
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.pop(context, _service);
          },
          child: const Text('Add service'),
        ),
    ],
  );
}

class _ReferDialog extends StatefulWidget {
  const _ReferDialog();

  @override
  State<_ReferDialog> createState() => _ReferDialogState();
}

class _ReferDialogState extends State<_ReferDialog> {
  final _form = GlobalKey<FormState>();
  final _facility = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _facility.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Refer elsewhere'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('The visit ends here. The stations still ahead are cancelled.'),
            const SizedBox(height: 16),
            TextFormField(
              controller: _facility,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Referred to', hintText: 'For example: district hospital'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Type where the patient is referred' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _reason,
              decoration: const InputDecoration(labelText: 'Reason'),
              validator: requiredReason,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, (facility: _facility.text.trim(), reason: _reason.text.trim()));
          }
        },
        child: const Text('Refer and end visit'),
      ),
    ],
  );
}

// ------------------------------------------------------------------ empty and error

/// The left column when this login has no form to fill here.
class _NoForm extends StatelessWidget {
  const _NoForm(this.message);

  final String message;

  @override
  Widget build(BuildContext context) =>
      StaffWaiting(icon: Icons.visibility_outlined, title: 'Nothing to record for you here', message: message);
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry, required this.onBack});

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, size: 40, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text('Could not open this patient', style: text.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(message, style: text.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (onRetry != null) FilledButton(onPressed: onRetry, child: const Text('Try again')),
                  OutlinedButton(onPressed: onBack, child: const Text('Back to the queue')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
