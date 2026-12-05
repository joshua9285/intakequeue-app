import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show SectionCard;
import '../../../data/models/desk.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../widgets/card_check.dart';
import '../widgets/issued_number_panel.dart';
import '../widgets/patient_finder.dart';
import '../widgets/patient_form.dart';
import '../widgets/priority_picker.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';
import '../../../core/widgets/paragraph.dart';

/// Walk-in (Fig. 9, 10): find the patient (or register them, with consent), check their
/// PhilHealth or PWD card, choose one of today's services, confirm the priority lane, and give
/// a queue number. The database checks the consent, the schedule and the day's walk-in limit.
class WalkInScreen extends StatefulWidget {
  const WalkInScreen({super.key, required this.source, this.patientId});

  final DeskSource source;

  /// From Check in's "Serve as walk-in" (`?patient=12`): the search is skipped.
  final int? patientId;

  @override
  State<WalkInScreen> createState() => _WalkInScreenState();
}

class _WalkInScreenState extends State<WalkInScreen> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();

  List<DeskService>? _services;
  List<PriorityGroup> _groups = const [];

  DeskPatient? _patient;
  bool _loadingPatient = false;
  bool _newPatient = false;

  /// Registered on this page: their cards were just typed in the form, so they are not asked again.
  bool _registeredHere = false;
  CardDetails? _cards;
  String? _serviceId;
  String _visitType = 'returning';
  String? _priority;
  bool _busy = false;
  String? _error;
  IssuedNumber? _issued;

  @override
  void initState() {
    super.initState();
    _loadLists();
    final id = widget.patientId;
    if (id != null) _loadPatient(id);
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _loadLists() async {
    try {
      final services = await widget.source.servicesToday();
      final groups = await widget.source.priorityGroups();
      if (mounted) {
        setState(() {
          _services = services;
          _groups = groups;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  Future<void> _loadPatient(int id) async {
    setState(() => _loadingPatient = true);
    try {
      final patient = await widget.source.patient(id);
      if (mounted) _choose(patient);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _loadingPatient = false);
    }
  }

  void _choose(DeskPatient patient, {bool registered = false}) => setState(() {
    _patient = patient;
    _cards = patient.cards;
    _newPatient = false;
    _registeredHere = registered;
    _visitType = registered ? 'new' : 'returning';
    _priority = null;
    _error = null;
  });

  void _change() => setState(() {
    _patient = null;
    _cards = null;
    _registeredHere = false;
    _priority = null;
    _error = null;
  });

  Future<void> _give() async {
    final patient = _patient, cards = _cards, service = _serviceId;
    if (_busy || patient == null || cards == null || service == null) return;
    if (!(_form.currentState?.validate() ?? true)) return;
    // Disabled at once, so a second tap cannot give a second number.
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (cards.toRow().toString() != patient.cards.toRow().toString()) {
        await widget.source.saveCards(patient.id, cards);
      }
      final issued = await widget.source.walkIn(
        patient.id,
        service,
        priority: _priority,
        visitType: _visitType,
        reason: _reason.text,
      );
      if (mounted) setState(() => _issued = issued);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _nextPatient() {
    setState(() {
      _change();
      _newPatient = false;
      _serviceId = null;
      _issued = null;
      _reason.clear();
    });
    if (widget.patientId != null) GoRouter.maybeOf(context)?.go(Routes.deskWalkIn);
  }

  @override
  Widget build(BuildContext context) {
    final issued = _issued;
    return StaffPage(
      title: 'Walk-in',
      intro: 'Find the patient first. Register only if they are not found.',
      children: [
        // Left: who the patient is. Right: the visit, then the number.
        StaffColumns(
          main: [_patientCard(context)],
          side: issued != null
              ? [IssuedNumberPanel(issued: issued, onNext: _nextPatient)]
              : [if (_patient != null) ..._visit(context)],
          waiting: const StaffWaiting(
            icon: Icons.assignment_outlined,
            title: 'Visit',
            message: 'Find or register the patient first. Then choose the service, visit type and priority here.',
          ),
        ),
      ],
    );
  }

  Widget _patientCard(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final patient = _patient;
    if (_loadingPatient) {
      return const SectionCard(
        title: 'Patient',
        children: [Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator())],
      );
    }
    if (patient != null) {
      final age = patient.age;
      return SectionCard(
        title: 'Patient',
        // Once the number is given, the patient stays; Next patient starts over.
        action: _issued != null ? null : TextButton(onPressed: _busy ? null : _change, child: const Text('Change')),
        children: [
          Text(
            '${patient.lastName}, ${patient.firstName}',
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Paragraph(
            [
              if (patient.birthdate != null) '${Fmt.date(patient.birthdate!)}${age == null ? '' : ' · $age years old'}',
              ?patient.barangay,
              patient.patientNo,
            ].join(' · '),
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      );
    }
    if (_newPatient) {
      return SectionCard(
        title: 'New patient',
        action: TextButton(onPressed: () => setState(() => _newPatient = false), child: const Text('Back to search')),
        children: [
          PatientForm(source: widget.source, onSaved: (p) => _choose(p, registered: true), onUseExisting: _choose),
        ],
      );
    }
    return SectionCard(
      title: 'Find the patient',
      children: [
        PatientFinder(source: widget.source, onPick: _choose, onNew: () => setState(() => _newPatient = true)),
        if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!)],
      ],
    );
  }

  List<Widget> _visit(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final heading = text.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    final patient = _patient!;
    final cards = _cards!;
    final services = _services;
    return [
      SectionCard(
        title: 'Visit',
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (services == null)
                  const Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator())
                else if (services.isEmpty)
                  Paragraph('No service takes walk-ins today.', style: text.bodyLarge)
                else
                  AppDropdown<String>(
                    label: 'Service',
                    value: _serviceId,
                    items: [for (final s in services) (s.serviceId, s.name)],
                    onChanged: (id) => setState(() => _serviceId = id),
                  ),
                const SizedBox(height: 20),
                Text('Visit type', style: heading),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'new', label: Text('First visit')),
                      ButtonSegment(value: 'returning', label: Text('Returning')),
                    ],
                    selected: {_visitType},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => setState(() => _visitType = v.first),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _reason,
                  decoration: const InputDecoration(
                    labelText: 'Reason for the visit (optional)',
                    hintText: 'For example: fever for 3 days',
                  ),
                ),
                if (!_registeredHere) ...[
                  const Divider(height: 36),
                  CardCheck(
                    key: ValueKey('cards-${patient.id}'),
                    initial: cards,
                    showUncheckedHint: true,
                    requireNumbers: false,
                    onChanged: (c) => setState(() => _cards = c),
                  ),
                ],
                const Divider(height: 36),
                PriorityPicker(
                  key: ValueKey('priority-${patient.id}'),
                  groups: _groups,
                  age: patient.age,
                  pwdChecked: CardCheck.pwdSeen(cards),
                  onChanged: (code) => setState(() => _priority = code),
                ),
              ],
            ),
          ),
        ],
      ),
      if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 16)],
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: _busy || _serviceId == null ? null : _give,
          icon: const Icon(Icons.confirmation_number_outlined),
          label: const Text('Give queue number'),
        ),
      ),
      if (_serviceId == null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Paragraph('Choose a service first.', style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ),
    ];
  }
}
