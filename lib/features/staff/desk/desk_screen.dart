import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart' show StatusPill;
import '../../../data/models/desk.dart';
import '../../../data/models/station_queue.dart';
import '../../../data/repositories/desk_source.dart';
import '../widgets/desk_booking_panel.dart';
import '../widgets/live_chip.dart';
import '../widgets/staff_page.dart';
import '../../../core/widgets/paragraph.dart';

/// Front desk (Fig. 8, 9, 13): today's bookings by time slot, the day's counters, and the way
/// into Check in, Walk-in and a desk booking. Updates live as other desks work.
class DeskScreen extends StatefulWidget {
  const DeskScreen({super.key, required this.source});

  final DeskSource source;

  @override
  State<DeskScreen> createState() => _DeskScreenState();
}

class _DeskScreenState extends State<DeskScreen> {
  List<DeskBooking>? _bookings;
  DeskCounts? _counts;
  String? _error;
  String _search = '';

  /// Open when booking; [_bookFor] is set by "Book again".
  bool _booking = false;
  DeskPatient? _bookFor;
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.source.changes().listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final bookings = await widget.source.todaysBookings();
      final counts = await widget.source.todaysCounts();
      if (mounted) {
        setState(() {
          _bookings = bookings;
          _counts = counts;
          _error = null;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  Future<void> _bookAgain(DeskBooking b) async {
    try {
      final found = await widget.source.findPatients(b.patientNo ?? b.patientName);
      final patient = found.where((p) => p.id == b.patientId).firstOrNull;
      if (mounted) {
        setState(() {
          _bookFor = patient;
          _booking = true;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = QueueActionException.unexpected(e).message);
    }
  }

  List<DeskBooking> get _shown {
    final words = _search.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return [
      for (final b in _bookings ?? const <DeskBooking>[])
        if (words.every('${b.referenceNo} ${b.patientName} ${b.patientNo ?? ''}'.toLowerCase().contains)) b,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bookings = _bookings;
    final shown = _shown;
    return StaffPage(
      title: 'Front desk',
      intro: "Today's arrivals: booked patients, walk-ins and desk bookings.",
      status: LiveChip(sample: widget.source.isSample, reconnecting: _error != null && bookings != null),
      bandChildren: [
        _Counters(counts: _counts),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: () => context.go(Routes.deskCheckIn),
              icon: const Icon(Icons.qr_code_2_outlined),
              label: const Text('Check in'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go(Routes.deskWalkIn),
              icon: const Icon(Icons.directions_walk_outlined),
              label: const Text('Walk-in'),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() {
                _booking = true;
                _bookFor = null;
              }),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Book for a patient'),
            ),
          ],
        ),
      ],
      children: [
        if (_booking) ...[
          DeskBookingPanel(
            key: ValueKey(_bookFor?.id),
            source: widget.source,
            patient: _bookFor,
            onBooked: (_) => _load(),
            onRefused: _load,
            onClose: () => setState(() => _booking = false),
          ),
          const SizedBox(height: 8),
        ],
        Text("Today's bookings", style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Search today',
            hintText: 'Reference no., name or patient no.',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => _search = v),
        ),
        const SizedBox(height: 16),
        if (_error != null && bookings == null) ...[
          AppNotice(_error!),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(onPressed: _load, child: const Text('Try again')),
          ),
        ] else if (bookings == null)
          const Center(child: CircularProgressIndicator())
        else if (bookings.isEmpty)
          const Text('No bookings today. Walk-ins are registered under Walk-in.')
        else if (shown.isEmpty)
          const Text('No booking matches. Check the reference number or the spelling.')
        else
          for (final slot in {for (final b in shown) b.startsAt}) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: Text(
                Fmt.clock(slot),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            for (final b in shown.where((b) => b.startsAt == slot))
              _BookingRow(
                booking: b,
                onCheckIn: () => context.go('${Routes.deskCheckIn}?ref=${b.referenceNo}'),
                onBookAgain: () => _bookAgain(b),
              ),
          ],
      ],
    );
  }
}

/// Checked in, waiting and done today, in the band.
class _Counters extends StatelessWidget {
  const _Counters({required this.counts});

  final DeskCounts? counts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = counts;
    Widget count(String label, int? value) => Padding(
      padding: const EdgeInsets.only(right: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value == null ? '–' : '$value',
            style: text.headlineMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          Paragraph(label, style: text.bodyMedium),
        ],
      ),
    );
    return Semantics(
      liveRegion: true,
      child: Wrap(
        runSpacing: 8,
        children: [count('Checked in', c?.checkedIn), count('Waiting', c?.waiting), count('Done', c?.completed)],
      ),
    );
  }
}

class _BookingRow extends StatelessWidget {
  const _BookingRow({required this.booking, required this.onCheckIn, required this.onBookAgain});

  final DeskBooking booking;
  final VoidCallback onCheckIn;
  final VoidCallback onBookAgain;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final b = booking;
    final color = switch (b.shownStatus) {
      'Please reschedule' => c.called,
      'Checked in' => c.inService,
      'Completed' => c.completed,
      'No-show' || 'Cancelled' => c.skipped,
      _ => c.waiting,
    };
    final action = b.canCheckIn
        ? FilledButton(onPressed: onCheckIn, child: const Text('Check in'))
        : b.needsReschedule && b.status == 'booked'
        ? OutlinedButton(onPressed: onBookAgain, child: const Text('Book again'))
        : null;
    final details = [
      b.serviceName,
      if (b.queueLabel != null) 'Number ${b.queueLabel}',
      if (b.expectedAt != null && b.status == 'booked') 'Expected ${Fmt.time(b.expectedAt!)}',
      if (b.rescheduleReason != null && b.needsReschedule) b.rescheduleReason!,
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 10,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 240, maxWidth: 560),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      b.referenceNo,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.patientName, style: text.titleMedium),
                        Paragraph(details, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [StatusPill(b.shownStatus, color), ?action],
            ),
          ],
        ),
      ),
    );
  }
}
