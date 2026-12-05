import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show SectionCard;
import '../../../data/models/desk.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import 'door_panel.dart';
import 'patient_finder.dart';
import 'patient_form.dart';
import '../../../core/widgets/paragraph.dart';

/// A desk booking (Fig. 13): for a patient without a phone, or one whose booking must move.
/// Patient, purpose, date and slot, the same choices as the patient's own booking page.
/// Inline on the Front desk, not a pop-up, so the list stays in view.
class DeskBookingPanel extends StatefulWidget {
  const DeskBookingPanel({
    super.key,
    required this.source,
    required this.onBooked,
    required this.onRefused,
    required this.onClose,
    this.patient,
  });

  final DeskSource source;

  /// Set by "Book again", so the desk does not search twice.
  final DeskPatient? patient;
  final ValueChanged<DeskBooking> onBooked;

  /// The list reloads after a refusal (a slot just filled, a booking already there).
  final VoidCallback onRefused;
  final VoidCallback onClose;

  @override
  State<DeskBookingPanel> createState() => _DeskBookingPanelState();
}

class _DeskBookingPanelState extends State<DeskBookingPanel> {
  DeskPatient? _patient;
  bool _newPatient = false;
  BookingCatalog? _catalog;
  String? _purpose;
  String? _serviceId;
  DateTime? _date;
  List<SlotOption>? _slots;
  int? _slotId;
  bool _busy = false;
  String? _error;
  DeskBooking? _booked;

  @override
  void initState() {
    super.initState();
    _patient = widget.patient;
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await widget.source.catalog();
      if (mounted) setState(() => _catalog = catalog);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  Future<void> _loadSlots() async {
    final service = _serviceId, date = _date;
    if (service == null || date == null) return;
    setState(() {
      _slots = null;
      _slotId = null;
    });
    try {
      final slots = await widget.source.slots(service, date);
      if (mounted && service == _serviceId && date == _date) setState(() => _slots = slots);
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  void _pickPurpose(String? code) {
    final purpose = _catalog?.purposes.where((p) => p.code == code).firstOrNull;
    setState(() {
      _purpose = code;
      if (purpose?.serviceId != null) _serviceId = purpose!.serviceId;
    });
    _loadSlots();
  }

  void _pickDate(DateTime? day) {
    if (day == null) return;
    setState(() => _date = DateTime(day.year, day.month, day.day));
    _loadSlots();
  }

  Future<void> _pickOtherDate(BookingCatalog catalog, DateTime today) async {
    final day = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(Duration(days: catalog.windowDays)),
      initialDate: _date ?? today,
      selectableDayPredicate: (d) => catalog.isOpenDate(d, today),
      helpText: 'Booking date',
    );
    _pickDate(day);
  }

  Future<void> _book() async {
    final patient = _patient, service = _serviceId, purpose = _purpose, date = _date, slot = _slotId;
    if (patient == null || service == null || purpose == null || date == null || slot == null) {
      setState(() => _error = 'Choose the patient, purpose, date and time first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final booked = await widget.source.book(
        patientId: patient.id,
        serviceId: service,
        purposeCode: purpose,
        slotId: slot,
        date: date,
      );
      if (!mounted) return;
      setState(() => _booked = booked);
      widget.onBooked(booked);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _error = QueueActionException.unexpected(e).message);
      widget.onRefused();
      _loadSlots();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _again() => setState(() {
    _patient = null;
    _newPatient = false;
    _purpose = null;
    _serviceId = null;
    _date = null;
    _slots = null;
    _slotId = null;
    _error = null;
    _booked = null;
  });

  @override
  Widget build(BuildContext context) {
    final close = TextButton.icon(onPressed: widget.onClose, icon: const Icon(Icons.close), label: const Text('Close'));
    final booked = _booked;
    return SectionCard(
      title: 'Desk booking',
      action: close,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: booked != null ? _done(booked) : _steps(context),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _done(DeskBooking b) => [
    DoorPanel(
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Booked. Give the patient this reference number', style: text.titleMedium),
              const SizedBox(height: 6),
              Semantics(
                liveRegion: true,
                child: Text(
                  b.referenceNo,
                  style: text.displaySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              const SizedBox(height: 8),
              Paragraph(
                [b.patientName, b.serviceName, if (_date != null) Fmt.date(_date!), Fmt.clock(b.startsAt)].join(' · '),
                style: text.bodyLarge,
              ),
            ],
          );
        },
      ),
    ),
    const SizedBox(height: 16),
    Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        FilledButton(onPressed: _again, child: const Text('Book another')),
        OutlinedButton(onPressed: widget.onClose, child: const Text('Done')),
      ],
    ),
  ];

  List<Widget> _steps(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final heading = text.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    final patient = _patient;
    final catalog = _catalog;
    final today = rhuToday();
    final tomorrow = today.add(const Duration(days: 1));

    final out = <Widget>[Text('1. Patient', style: heading), const SizedBox(height: 10)];
    if (patient != null) {
      out.add(
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${patient.lastName}, ${patient.firstName}', style: text.titleMedium),
                  Paragraph(
                    [
                      if (patient.birthdate != null) Fmt.date(patient.birthdate!),
                      ?patient.barangay,
                      patient.patientNo,
                    ].join(' · '),
                    style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => setState(() {
                _patient = null;
                _newPatient = false;
              }),
              child: const Text('Change'),
            ),
          ],
        ),
      );
    } else if (_newPatient) {
      out.add(
        PatientForm(
          source: widget.source,
          onSaved: (p) => setState(() {
            _patient = p;
            _newPatient = false;
          }),
          onUseExisting: (p) => setState(() {
            _patient = p;
            _newPatient = false;
          }),
        ),
      );
      out.add(
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(onPressed: () => setState(() => _newPatient = false), child: const Text('Back to search')),
        ),
      );
    } else {
      out.add(
        PatientFinder(
          source: widget.source,
          onPick: (p) => setState(() => _patient = p),
          onNew: () => setState(() => _newPatient = true),
        ),
      );
    }

    if (patient == null) {
      if (_error != null) out.addAll([const SizedBox(height: 12), AppNotice(_error!)]);
      return out;
    }

    out.addAll([
      const SizedBox(height: 24),
      Text('2. Purpose and service', style: heading),
      const SizedBox(height: 10),
    ]);
    if (catalog == null) {
      out.add(
        _error != null
            ? AppNotice(_error!)
            : const Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator()),
      );
      return out;
    }
    final service = catalog.serviceById(_serviceId);
    out.addAll([
      AppDropdown<String>(
        label: 'Purpose of visit',
        value: _purpose,
        items: [for (final p in catalog.purposes) (p.code, p.label)],
        onChanged: _pickPurpose,
      ),
      const SizedBox(height: 12),
      AppDropdown<String>(
        // Rebuilt when the purpose suggests another service.
        key: ValueKey('service-$_serviceId'),
        label: 'Service',
        value: _serviceId,
        items: [for (final s in catalog.services) (s.id, s.name)],
        onChanged: (id) {
          setState(() => _serviceId = id);
          _loadSlots();
        },
      ),
      if (service != null && !service.fitsAge(patient.age)) ...[
        const SizedBox(height: 8),
        Paragraph(
          'Check the service: it is usually for another age group.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
      const SizedBox(height: 24),
      Text('3. Date and time', style: heading),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _dateChip('Today', today, catalog, today),
          _dateChip('Tomorrow', tomorrow, catalog, today),
          ActionChip(
            avatar: const Icon(Icons.calendar_month_outlined, size: 18),
            label: Text(
              _date != null && !_sameDay(_date!, today) && !_sameDay(_date!, tomorrow)
                  ? Fmt.date(_date!)
                  : 'Pick a date',
            ),
            onPressed: () => _pickOtherDate(catalog, today),
          ),
        ],
      ),
    ]);

    if (_serviceId != null && _date != null) {
      final slots = _slots;
      out.add(const SizedBox(height: 16));
      if (slots == null) {
        out.add(const Align(alignment: Alignment.centerLeft, child: CircularProgressIndicator()));
      } else if (slots.isEmpty) {
        out.add(Paragraph('No time slots on this date. Choose another date.', style: text.bodyLarge));
      } else {
        out.add(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in slots)
                ChoiceChip(
                  label: Text(
                    s.isFull ? '${Fmt.clock(s.startsAt)} · Full' : '${Fmt.clock(s.startsAt)} · ${s.slotsLeft} left',
                  ),
                  selected: _slotId == s.slotId,
                  onSelected: s.isFull ? null : (_) => setState(() => _slotId = s.slotId),
                ),
            ],
          ),
        );
      }
    }

    out.addAll([
      if (_error != null) ...[const SizedBox(height: 16), AppNotice(_error!)],
      const SizedBox(height: 20),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(onPressed: _busy || _slotId == null ? null : _book, child: const Text('Book')),
      ),
    ]);
    return out;
  }

  Widget _dateChip(String label, DateTime day, BookingCatalog catalog, DateTime today) {
    final open = catalog.isOpenDate(day, today);
    return ChoiceChip(
      label: Text(open ? label : '$label · Closed'),
      selected: _date != null && _sameDay(_date!, day),
      onSelected: open ? (_) => _pickDate(day) : null,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}
