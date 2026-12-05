import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show SectionCard, StatusPill;
import '../../../data/models/desk.dart';
import '../../../data/models/patient_portal.dart' show rhuToday;
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../widgets/card_check.dart';
import '../widgets/issued_number_panel.dart';
import '../widgets/priority_picker.dart';
import '../widgets/staff_columns.dart';
import '../widgets/staff_page.dart';
import '../../../core/widgets/paragraph.dart';

/// Check in (Fig. 8, 10): the patient shows a reference number; the desk confirms who they are,
/// checks their PhilHealth or PWD card, confirms the priority lane, and gives today's queue number.
/// The database decides whether the booking can still be checked in (today, booked, before the cutoff).
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key, required this.source, this.reference});

  final DeskSource source;

  /// From Front desk (`?ref=IQ-000123`): the booking is looked up at once.
  final String? reference;

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  final _reference = TextEditingController();
  final _form = GlobalKey<FormState>();

  List<PriorityGroup> _groups = const [];

  /// The reference last searched, for "No booking with ...".
  String? _searched;
  bool _finding = false;
  DeskBooking? _booking;
  DeskPatient? _patient;
  CardDetails? _cards;
  String? _priority;
  bool _identity = false;
  bool _busy = false;
  String? _error;
  IssuedNumber? _issued;

  @override
  void initState() {
    super.initState();
    widget.source.priorityGroups().then((g) {
      if (mounted) setState(() => _groups = g);
    }, onError: (_) {});
    final ref = widget.reference;
    if (ref != null && ref.trim().isNotEmpty) {
      _reference.text = ref;
      _find();
    }
  }

  @override
  void didUpdateWidget(CheckInScreen old) {
    super.didUpdateWidget(old);
    final ref = widget.reference;
    if (ref != old.reference && ref != null && ref.trim().isNotEmpty) {
      _clear();
      _reference.text = ref;
      _find();
    }
  }

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  void _clear() {
    _searched = null;
    _booking = null;
    _patient = null;
    _cards = null;
    _priority = null;
    _identity = false;
    _error = null;
    _issued = null;
  }

  Future<void> _find() async {
    final typed = _reference.text.trim();
    if (typed.isEmpty) {
      setState(() => _error = 'Type the reference number, like IQ-000123.');
      return;
    }
    setState(() {
      _clear();
      _finding = true;
      _searched = DeskSource.normaliseReference(typed);
    });
    try {
      final booking = await widget.source.findBooking(typed);
      final patient = booking == null ? null : await widget.source.patient(booking.patientId);
      if (!mounted) return;
      setState(() {
        _booking = booking;
        _patient = patient;
        _cards = patient?.cards;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  Future<void> _checkIn() async {
    final booking = _booking, patient = _patient, cards = _cards;
    if (_busy || booking == null || patient == null || cards == null) return;
    if (!_form.currentState!.validate()) return;
    // Disabled at once, so a second tap cannot give a second number.
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (cards.toRow().toString() != patient.cards.toRow().toString()) {
        await widget.source.saveCards(patient.id, cards);
      }
      final issued = await widget.source.checkIn(booking.appointmentId, priority: _priority);
      if (mounted) setState(() => _issued = issued);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = QueueActionException.unexpected(e).message);
      await _reload();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// After a refusal: someone else may have checked the booking in, or the day moved on.
  Future<void> _reload() async {
    final booking = _booking;
    if (booking == null) return;
    try {
      final fresh = await widget.source.findBooking(booking.referenceNo);
      if (!mounted) return;
      setState(() {
        _booking = fresh;
        // The already-checked-in panel says it better than the refusal.
        if (fresh?.status == 'checked_in') _error = null;
      });
    } on Object {
      // Keep the refusal on screen; the desk can search again.
    }
  }

  void _nextPatient() {
    setState(() {
      _clear();
      _reference.clear();
    });
    if (widget.reference != null) GoRouter.maybeOf(context)?.go(Routes.deskCheckIn);
  }

  void _serveAsWalkIn() {
    final booking = _booking;
    context.go(booking == null ? Routes.deskWalkIn : '${Routes.deskWalkIn}?patient=${booking.patientId}');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final booking = _booking;
    return StaffPage(
      title: 'Check in',
      intro: "Type the reference number from the patient's booking, like IQ-000123.",
      children: [
        // Left: find the booking and see who it is. Right: the checks, then the number.
        StaffColumns(
          main: [
            _ReferenceField(controller: _reference, busy: _finding, onFind: _find),
            const SizedBox(height: 20),
            if (_finding)
              const Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator())
            else if (_issued == null) ...[
              if (booking != null)
                _BookingCard(booking: booking, patient: _patient)
              else if (_error != null)
                AppNotice(_error!)
              else if (_searched != null)
                Paragraph(
                  'No booking with $_searched. Check the number with the patient, or serve them under Walk-in.',
                  style: text.bodyLarge,
                ),
            ],
          ],
          side: _finding
              ? const []
              : _issued != null
              ? [IssuedNumberPanel(issued: _issued!, onNext: _nextPatient)]
              : booking != null
              ? _bookingSteps(context, booking)
              : const [],
          waiting: const StaffWaiting(
            icon: Icons.fact_check_outlined,
            title: 'Before the number',
            message: "Find the booking first. Then check the patient's identity, cards and priority here.",
          ),
        ),
      ],
    );
  }

  /// What comes after the booking card: the checks and the Check in button, or why it cannot.
  List<Widget> _bookingSteps(BuildContext context, DeskBooking b) {
    final today = rhuToday();
    final date = b.date;
    final otherDay = date != null && !(date.year == today.year && date.month == today.month && date.day == today.day);

    if (b.status == 'checked_in') {
      return [
        IssuedNumberPanel(
          issued: IssuedNumber(visitId: 0, queueLabel: b.queueLabel),
          already: true,
          onNext: _nextPatient,
        ),
      ];
    }
    final String? stop = otherDay
        ? 'This booking is for ${Fmt.date(date)}, not today. Serve the patient as a walk-in, '
              'or book again from Front desk.'
        : b.status != 'booked'
        ? 'This booking is ${b.shownStatus.toLowerCase()}. Serve the patient as a walk-in.'
        : b.needsReschedule
        ? 'This booking is marked Please reschedule (${b.rescheduleReason ?? 'the RHU changed the schedule'}). '
              'Serve the patient as a walk-in, or book again from Front desk.'
        : null;
    if (stop != null) {
      return [AppNotice(stop), const SizedBox(height: 16), _walkInButton()];
    }
    return _checks(context);
  }

  Widget _walkInButton() => Align(
    alignment: Alignment.centerLeft,
    child: OutlinedButton.icon(
      onPressed: _serveAsWalkIn,
      icon: const Icon(Icons.directions_walk_outlined),
      label: const Text('Serve as walk-in'),
    ),
  );

  List<Widget> _checks(BuildContext context) {
    final patient = _patient;
    final cards = _cards;
    if (patient == null || cards == null) return const [];
    final error = _error;
    return [
      SectionCard(
        title: 'Before the number',
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _identity,
                  onChanged: _busy ? null : (v) => setState(() => _identity = v ?? false),
                  title: const Text('Identity checked (name and birthdate)'),
                  subtitle: const Text('Ask the patient to say both, then compare them with the booking.'),
                ),
                const Divider(height: 28),
                CardCheck(
                  initial: cards,
                  showUncheckedHint: true,
                  requireNumbers: false,
                  onChanged: (c) => setState(() => _cards = c),
                ),
                const Divider(height: 28),
                PriorityPicker(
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
      if (error != null) ...[
        AppNotice(error),
        if (error.toLowerCase().contains('serve as walk-in')) ...[const SizedBox(height: 12), _walkInButton()],
        const SizedBox(height: 16),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: _busy || !_identity ? null : _checkIn,
          icon: const Icon(Icons.how_to_reg_outlined),
          label: const Text('Check in'),
        ),
      ),
      if (!_identity)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Paragraph(
            'Tick Identity checked first.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
    ];
  }
}

class _ReferenceField extends StatelessWidget {
  const _ReferenceField({required this.controller, required this.busy, required this.onFind});

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onFind;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Expanded(
        child: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Reference number',
            hintText: 'IQ-000123',
            prefixIcon: Icon(Icons.confirmation_number_outlined),
          ),
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => onFind(),
        ),
      ),
      const SizedBox(width: 12),
      FilledButton.icon(onPressed: busy ? null : onFind, icon: const Icon(Icons.search), label: const Text('Find')),
    ],
  );
}

/// Who booked, for what, and when: what the desk compares with the patient in front of them.
class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.patient});

  final DeskBooking booking;
  final DeskPatient? patient;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final b = booking;
    final birth = patient?.birthdate ?? b.birthdate;
    final age = patient?.age;
    final color = switch (b.shownStatus) {
      'Please reschedule' => c.called,
      'Checked in' => c.inService,
      'Completed' => c.completed,
      'No-show' || 'Cancelled' => c.skipped,
      _ => c.waiting,
    };
    final facts = [
      ('Reference', b.referenceNo),
      ('Birthdate', birth == null ? 'Not given' : '${Fmt.date(birth)}${age == null ? '' : ' · $age years old'}'),
      ('Service', b.serviceName),
      (
        'Time',
        [
          if (b.date != null) Fmt.date(b.date!),
          Fmt.clock(b.startsAt),
          if (b.expectedAt != null && b.status == 'booked') 'expected ${Fmt.time(b.expectedAt!)}',
        ].join(' · '),
      ),
    ];
    return SectionCard(
      title: b.patientName,
      action: StatusPill(b.shownStatus, color),
      children: [
        Wrap(
          spacing: 32,
          runSpacing: 14,
          children: [
            for (final (label, value) in facts)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 150),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Paragraph(label, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    Text(value, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
