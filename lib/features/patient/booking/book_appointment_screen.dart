import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../widgets/slot_picker.dart';
import '../../../core/widgets/paragraph.dart';

/// Book an appointment (Fig. 3, roadmap J5). Owner: Jane Arianne A. Gaela.
///
/// Four steps, as in the design preview: who, purpose and service, day and time slot, review; then the booked page.
/// Slots and seats come from the database; it also refuses a booking that is full, closed or already made,
/// and this page shows its reason.
class BookAppointmentScreen extends StatefulWidget {
  const BookAppointmentScreen({super.key, required this.source});

  final PatientPortalSource source;

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  static const _steps = ['Patient', 'Purpose of visit', 'Day and time', 'Review', 'Booked'];

  List<Person>? _people;
  BookingCatalog? _catalog;
  String? _loadError;

  int _step = 0;
  Person? _person;
  VisitPurpose? _purpose;
  String? _serviceId;
  final _details = TextEditingController();
  DateTime? _date;
  SlotOption? _slot;
  String? _error, _stepError;
  bool _busy = false;
  AppointmentItem? _booked;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final results = await Future.wait([widget.source.family(), widget.source.catalog()]);
      if (!mounted) return;
      setState(() {
        _people = results[0] as List<Person>;
        _catalog = results[1] as BookingCatalog;
        if (_people!.length == 1) _person = _people!.first;
      });
    } on PortalException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) setState(() => _loadError = 'Booking could not be loaded. Check your internet connection.');
    }
  }

  BookableService? get _service => _catalog?.serviceById(_serviceId);

  void _next() {
    String? problem;
    if (_step == 0 && _person == null) problem = 'Choose who the appointment is for.';
    if (_step == 1) {
      if (_purpose == null) {
        problem = 'Choose why you are visiting.';
      } else if (_serviceId == null) {
        problem = 'Choose a service.';
      } else if (_purpose!.asksDetails && _details.text.trim().isEmpty) {
        problem = 'Please tell us a little about the reason.';
      }
    }
    if (_step == 2 && _slot == null) problem = 'Choose a time slot.';
    setState(() {
      _stepError = problem;
      if (problem == null) _step++;
    });
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final booked = await widget.source.book(
        person: _person!,
        serviceId: _serviceId!,
        purposeCode: _purpose!.code,
        slot: _slot!,
        date: _date!,
        details: _details.text,
      );
      if (mounted) {
        setState(() {
          _booked = booked;
          _step = 4;
        });
      }
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The booking was not saved. Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final catalog = _catalog;
    return PatientPage(
      title: context.tr('Book an appointment'),
      // Four choices to make; the page after them only confirms the booking.
      subtitle: catalog == null || _step >= 4 ? null : 'Step ${_step + 1} of 4: ${_steps[_step]}',
      sample: widget.source.isSample,
      children: [
        if (_loadError != null)
          PageError(_loadError!, onRetry: _load)
        else if (catalog == null)
          const PageLoading()
        else if (catalog.services.isEmpty || catalog.purposes.isEmpty)
          const PageBanner(
            'Online booking is not open yet. Please register at the RHU front desk.',
            icon: Icons.info_outline,
          )
        else ...[
          if (_step < 4)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Semantics(
                label: context.tr('Step {v} of 4', {'v': _step + 1}),
                child: LinearProgressIndicator(
                  value: (_step + 1) / 4,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  backgroundColor: scheme.surfaceContainerHigh,
                ),
              ),
            ),
          ..._content(context, catalog),
          if (_step < 4) ...[
            if (_stepError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_stepError!)),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_error!)),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (_step > 0)
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _step--;
                            _stepError = _error = null;
                          }),
                    child: Text(context.tr('Back')),
                  ),
                FilledButton(
                  onPressed: _busy ? null : (_step == 3 ? _confirm : _next),
                  child: Text(_step == 3 ? (_busy ? context.tr('Booking...') : context.tr('Confirm appointment')) : context.tr('Continue')),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  List<Widget> _content(BuildContext context, BookingCatalog catalog) => switch (_step) {
    0 => _whoStep(context),
    1 => _purposeStep(context, catalog),
    2 => [
      SectionCard(
        title: _service?.name ?? 'Day and time',
        children: [
          SlotPicker(
            key: ValueKey('$_serviceId'),
            source: widget.source,
            catalog: catalog,
            serviceId: _serviceId!,
            date: _date,
            slot: _slot,
            onChanged: (d, s) => setState(() {
              _date = d;
              _slot = s;
            }),
          ),
        ],
      ),
    ],
    3 => [
      if (_urgent) PageBanner(_urgentText, icon: Icons.warning_amber, strong: true, color: _called(context)),
      SectionCard(
        title: context.tr('Your booking'),
        children: [
          ..._summary(),
          const SizedBox(height: 12),
          Paragraph(
            context.tr(
              'Please come before your time slot and bring your reference number. Running late? Tell the front desk '
              'when you arrive. If nobody comes, the booking is marked as missed.',
            ),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    ],
    _ => _bookedStep(context),
  };

  Color _called(BuildContext context) => Theme.of(context).extension<QueueStatusColors>()!.called;

  bool get _urgent => (_purpose?.isUrgent ?? false) || (_service?.isUrgent ?? false);
  String get _urgentText =>
      _service?.urgentMessage ??
      'This may be urgent. Come to the RHU at once; do not wait for your booked time. Tell the front desk when you '
          'arrive. You will be attended to outside the queue.';

  List<Widget> _whoStep(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final today = rhuToday();
    return [
      SectionCard(
        title: context.tr('Who is it for?'),
        children: [
          RadioGroup<int>(
            groupValue: _person?.id,
            onChanged: (id) => setState(() => _person = _people!.firstWhere((p) => p.id == id)),
            child: Column(
              children: [
                for (final p in _people!)
                  RadioListTile<int>(
                    value: p.id,
                    contentPadding: EdgeInsets.zero,
                    title: Text(p.fullName, style: text.titleMedium),
                    subtitle: Paragraph(
                      [p.relationshipLabel, p.ageGroupOn(today)].where((e) => e.isNotEmpty).join(' · '),
                      style: text.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => context.go(Routes.patientFamilyNew),
                icon: const Icon(Icons.person_add_alt),
                label: Text(context.tr('Add a family member')),
              ),
              TextButton.icon(
                onPressed: () => context.go(Routes.patientProfile),
                icon: const Icon(Icons.badge_outlined),
                label: Text(context.tr('Review my profile')),
              ),
            ],
          ),
          Paragraph(context.tr('Check that the profile is up to date. It is used on every visit.'), style: text.bodyMedium),
        ],
      ),
    ];
  }

  List<Widget> _purposeStep(BuildContext context, BookingCatalog catalog) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final service = _service;
    final age = _person?.ageOn(rhuToday());
    return [
      SectionCard(
        title: context.tr('Why are you visiting?'),
        children: [
          AppDropdown<String>(
            label: context.tr('Purpose of the visit'),
            helper: 'Why you are coming. The service for it is chosen for you.',
            value: _purpose?.code,
            items: [for (final p in catalog.purposes) (p.code, p.label)],
            onChanged: (code) => setState(() {
              _purpose = catalog.purposes.firstWhere((p) => p.code == code);
              // The purpose suggests a service; the patient can still change it.
              _serviceId = catalog.serviceById(_purpose!.serviceId)?.id;
              _slot = null;
              _date = null;
              _stepError = null;
            }),
          ),
          if (_purpose != null) ...[
            const SizedBox(height: 14),
            AppDropdown<String>(
              key: ValueKey('service-${_purpose!.code}'),
              label: context.tr('Service'),
              helper: 'The RHU program that handles it. Change it only if the RHU told you another one.',
              value: _serviceId,
              items: [for (final s in catalog.services) (s.id, s.name)],
              onChanged: (id) => setState(() {
                _serviceId = id;
                _slot = null;
                _date = null;
                _stepError = null;
              }),
            ),
            if (service != null) ...[
              const SizedBox(height: 8),
              if (service.description != null) Paragraph(service.description!, style: text.bodyLarge),
              if (service.scheduleNote != null)
                Paragraph(
                  context.tr('Schedule: {scheduleNote}', {'scheduleNote': service.scheduleNote}),
                  style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
            if (service != null && !service.fitsAge(age)) ...[
              const SizedBox(height: 12),
              PageBanner(
                '${service.name} is usually for ${_ageRange(service)}. You can still book it; the RHU checks at the desk.',
                icon: Icons.info_outline,
              ),
            ],
            if (_urgent) ...[
              const SizedBox(height: 12),
              PageBanner(_urgentText, icon: Icons.warning_amber, strong: true, color: _called(context)),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _details,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: context.tr(_purpose!.asksDetails ? 'Details' : 'Details (optional)'),
                helperText: context.tr('Say it in your own words. No medical history is needed here.'),
                helperMaxLines: 3,
              ),
            ),
          ],
        ],
      ),
    ];
  }

  static String _ageRange(BookableService s) => switch ((s.minAge, s.maxAge)) {
    (final a?, final b?) => 'ages $a to $b',
    (final a?, null) => 'ages $a and up',
    (null, final b?) => 'ages $b and below',
    _ => 'certain ages',
  };

  List<Widget> _summary() => [
    InfoRow('Patient', _person!.fullName),
    InfoRow('Purpose', _purpose!.label),
    InfoRow('Service', _service?.name ?? ''),
    InfoRow('Day', dayLabel(_date!)),
    InfoRow('Time slot', slotRange(_slot!)),
    // A turn to the minute is only honest for today; for a later day My queue shows it on the day.
    if (_slot!.estimatedTime != null && _date == rhuToday()) InfoRow('Estimated turn', Fmt.clock(_slot!.estimatedTime!)),
    InfoRow('Place', 'RHU Luisiana'),
  ];

  List<Widget> _bookedStep(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final booked = _booked!;
    return [
      if (_urgent) PageBanner(_urgentText, icon: Icons.warning_amber, strong: true, color: _called(context)),
      SectionCard(
        title: context.tr('You are booked'),
        children: [
          // The one thing to keep: the reference number, in its own box so nobody mixes it up with the queue number.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ExcludeSemantics(child: Icon(Icons.check_circle_outline, color: scheme.onSecondaryContainer)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('Bring this reference number'),
                        style: text.titleMedium?.copyWith(color: scheme.onSecondaryContainer),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Semantics(
                  label: context.tr('Reference number {referenceNo}', {'referenceNo': booked.referenceNo}),
                  child: SelectableText(
                    booked.referenceNo,
                    style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: scheme.onSecondaryContainer),
                  ),
                ),
                const SizedBox(height: 4),
                Paragraph(
                  context.tr('Show it at the front desk. Take a screenshot or write it down.'),
                  style: text.bodyLarge?.copyWith(color: scheme.onSecondaryContainer),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (booked.queueLabel != null) ...[
            InfoRow('Queue number', booked.queueLabel!),
            Paragraph(
              context.tr('This is the number called on the day. You do not need to remember it: My queue shows it.'),
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
          ],
          ..._summary(),
          const SizedBox(height: 12),
          Paragraph(
            context.tr('1. Arrive at the RHU on your day.\n'
            '2. Staff check your reference number and identity, then check you in.\n'
            '3. Follow your number on My queue. The estimated turn can move.'),
            style: text.bodyLarge,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton(onPressed: () => context.go(Routes.patient), child: Text(context.tr('Go to my home'))),
              OutlinedButton(
                onPressed: () => context.go(Routes.patientAppointments),
                child: Text(context.tr('My appointments')),
              ),
            ],
          ),
        ],
      ),
    ];
  }
}
