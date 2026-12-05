import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../widgets/slot_picker.dart';
import '../../../core/widgets/paragraph.dart';

/// My appointments (Fig. 4, roadmap J5). Owner: Jane Arianne A. Gaela.
///
/// Every booking of the account holder and their family: upcoming first, then past ones.
/// A booked (not yet checked-in) appointment can be rescheduled or cancelled. Rescheduling keeps the
/// reference number; a new day gives a new queue number. The database enforces who may change what.
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key, required this.source});

  final PatientPortalSource source;

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  List<AppointmentItem>? _items;
  String? _loadError, _actionError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final items = await widget.source.appointments();
      if (mounted) setState(() => _items = items);
    } on PortalException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _loadError = 'Your appointments could not be loaded. Check your internet connection.');
      }
    }
  }

  /// Runs a change, then reads the list again so the page shows what the database now says.
  Future<void> _change(Future<void> Function() action, String done) async {
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr(done))));
    } on PortalException catch (e) {
      if (mounted) setState(() => _actionError = e.message);
    } catch (_) {
      if (mounted) setState(() => _actionError = 'That did not work. Check your internet connection and try again.');
    }
    if (mounted) {
      await _load();
      setState(() => _busy = false);
    }
  }

  Future<void> _cancel(AppointmentItem a) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(context.tr('Cancel {referenceNo}?', {'referenceNo': a.referenceNo})),
        content: Text(context.tr('The time slot is given to other patients. You can book again later.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(context.tr('Keep appointment'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(context.tr('Cancel appointment'))),
        ],
      ),
    );
    if (yes == true) await _change(() => widget.source.cancel(a), '${a.referenceNo} was cancelled.');
  }

  Future<void> _reschedule(AppointmentItem a) async {
    final BookingCatalog catalog;
    try {
      catalog = await widget.source.catalog();
    } catch (_) {
      if (mounted) setState(() => _actionError = 'The time slots could not be loaded. Please try again.');
      return;
    }
    if (!mounted) return;
    DateTime? date;
    SlotOption? slot;
    final moved = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(context.tr('Reschedule {referenceNo}', {'referenceNo': a.referenceNo})),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Paragraph(
                    context.tr('${a.serviceName} for ${a.personName}. The reference number stays the same. '
                    'A new day gives a new queue number.'),
                    style: Theme.of(c).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 16),
                  SlotPicker(
                    source: widget.source,
                    catalog: catalog,
                    serviceId: a.serviceId,
                    onChanged: (d, s) => set(() {
                      date = d;
                      slot = s;
                    }),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(context.tr('Back'))),
            FilledButton(
              onPressed: slot == null ? null : () => Navigator.pop(c, true),
              child: Text(context.tr('Move booking')),
            ),
          ],
        ),
      ),
    );
    if (moved == true && date != null && slot != null) {
      await _change(
        () => widget.source.reschedule(a, slot: slot!, date: date!),
        '${a.referenceNo} was moved to ${dayLabel(date!)}, ${Fmt.clock(slot!.startsAt)}.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final upcoming = [
      for (final a in items ?? const <AppointmentItem>[])
        if (a.isUpcoming) a,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final past = [
      for (final a in items ?? const <AppointmentItem>[])
        if (!a.isUpcoming) a,
    ];
    return PatientPage(
      title: context.tr('My appointments'),
      subtitle: context.tr('Bookings for you and your family.'),
      sample: widget.source.isSample,
      action: FilledButton.icon(
        onPressed: () => context.go(Routes.patientBook),
        icon: const Icon(Icons.add),
        label: Text(context.tr('Book an appointment')),
      ),
      children: [
        if (_actionError != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_actionError!)),
        if (_loadError != null)
          PageError(_loadError!, onRetry: _load)
        else if (items == null)
          const PageLoading()
        else if (items.isEmpty)
          const PageBanner(
            'No appointments yet. Choose "Book an appointment" to make one.',
            icon: Icons.event_note_outlined,
          )
        else ...[
          PageSection(
            title: context.tr('Upcoming'),
            children: [
              if (upcoming.isEmpty)
                Paragraph(context.tr('Nothing upcoming.'), style: Theme.of(context).textTheme.bodyLarge)
              else
                for (final a in upcoming)
                  _AppointmentTile(a: a, busy: _busy, onReschedule: () => _reschedule(a), onCancel: () => _cancel(a)),
            ],
          ),
          if (past.isNotEmpty)
            PageSection(
              title: context.tr('Past'),
              children: [for (final a in past) _AppointmentTile(a: a, busy: _busy)],
            ),
        ],
      ],
    );
  }
}

/// One booking: service, who, when, reference, status, and the actions that are allowed.
class _AppointmentTile extends StatelessWidget {
  const _AppointmentTile({required this.a, required this.busy, this.onReschedule, this.onCancel});

  final AppointmentItem a;
  final bool busy;
  final VoidCallback? onReschedule, onCancel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final status = colors.forStatus(a.colourKey);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: a.needsReschedule && a.canChange ? status : scheme.outlineVariant, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(a.serviceName, style: text.titleMedium),
              StatusPill(a.statusLabel, status),
            ],
          ),
          const SizedBox(height: 8),
          Paragraph('${a.personName} · ${dayLabel(a.date)}, ${Fmt.clock(a.startsAt)}', style: text.bodyLarge),
          Paragraph(
            context.tr('Reference {number}', {'number': a.referenceNo}) +
                (a.queueLabel == null ? '' : ' · ${context.tr('Queue number {number}', {'number': a.queueLabel})}'),
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (a.needsReschedule && a.canChange) ...[
            const SizedBox(height: 12),
            PageBanner(
              a.rescheduleReason ?? 'The RHU changed its schedule. Please choose a new day or time.',
              icon: Icons.info_outline,
              strong: true,
              color: status,
            ),
          ],
          if (a.canChange) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                // Filled when the RHU asked for a new time; outlined otherwise. (A grey tonal button looked
                // switched off to older patients.)
                if (a.needsReschedule)
                  FilledButton.icon(
                    onPressed: busy ? null : onReschedule,
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: Text(context.tr('Reschedule')),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: busy ? null : onReschedule,
                    icon: const Icon(Icons.edit_calendar_outlined),
                    label: Text(context.tr('Reschedule')),
                  ),
                // A quiet text button: cancelling is less common than rescheduling, and it asks first.
                TextButton.icon(
                  onPressed: busy ? null : onCancel,
                  icon: const Icon(Icons.event_busy_outlined),
                  label: Text(context.tr('Cancel')),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
