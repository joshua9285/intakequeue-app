import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../core/widgets/queue_ticket.dart';
import '../../../data/models/my_queue.dart';
import '../../../data/repositories/my_queue_repository.dart';
import '../../display/display_widgets.dart' show LiveStatus;

/// My queue (Fig. 5, roadmap J6). Owner: Jane Arianne A. Gaela.
///
/// The live queue card on the patient's phone during the visit: one ticket per person with a visit
/// today (the account holder first, then family). Only queue numbers and first names are shown;
/// the database only returns this account's own people.
class QueueStatusScreen extends StatefulWidget {
  const QueueStatusScreen({super.key, required this.source});

  final MyQueueSource source;

  @override
  State<QueueStatusScreen> createState() => _QueueStatusScreenState();
}

class _QueueStatusScreenState extends State<QueueStatusScreen> {
  StreamSubscription<MyQueueSnapshot>? _sub;
  Timer? _clock;
  MyQueueSnapshot? _snapshot;
  DateTime? _lastUpdate;
  bool _reconnecting = false;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _listen();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void didUpdateWidget(QueueStatusScreen old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _listen();
  }

  void _listen() {
    _sub?.cancel();
    _sub = widget.source.watch().listen(
      (s) => setState(() {
        _snapshot = s;
        _lastUpdate = DateTime.now();
        _reconnecting = false;
      }),
      // Keep the last numbers on screen; only the status line changes.
      onError: (_) => setState(() => _reconnecting = true),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final snapshot = _snapshot;
    final status = LiveStatus(
      sample: widget.source.isSample,
      reconnecting: _reconnecting,
      now: _now,
      // Shown in Philippine time, like every time on this page.
      lastUpdate: MyQueueSnapshot.manila(_lastUpdate?.toUtc().toIso8601String()),
    );
    final wide = MediaQuery.sizeOf(context).width >= 840;

    return SingleChildScrollView(
      padding: EdgeInsets.all(wide ? 24 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.tr('My queue'), style: text.headlineMedium),
              const SizedBox(height: 4),
              Semantics(
                liveRegion: true,
                child: Text(
                  snapshot == null ? context.tr('Connecting to your queue…') : status.line,
                  style: text.bodyMedium?.copyWith(
                    color: _reconnecting ? colors.skipped : scheme.onSurfaceVariant,
                    fontWeight: _reconnecting ? FontWeight.w700 : null,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (snapshot == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.cards.isEmpty) ...[
                const _NoVisit(),
                const SizedBox(height: 24),
              ] else
                for (final card in snapshot.cards) ...[_PersonCard(card: card), const SizedBox(height: 32)],
              Text(
                context.tr('Updates by itself. Estimates can change.'),
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nothing booked or checked in today.
class _NoVisit extends StatelessWidget {
  const _NoVisit();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.confirmation_number_outlined, size: 40, color: scheme.secondary),
            const SizedBox(height: 12),
            Text(context.tr('No visit today'), style: text.headlineSmall),
            const SizedBox(height: 4),
            Text(context.tr('You have no appointment or visit at the RHU today.'), style: text.bodyLarge),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => context.go(Routes.patientBook), child: Text(context.tr('Book an appointment'))),
          ],
        ),
      ),
    );
  }
}

/// One person's ticket, the messages about it, and their stations.
class _PersonCard extends StatelessWidget {
  const _PersonCard({required this.card});

  final MyQueueCard card;

  /// Messages above the ticket: strong alerts for what needs the patient to act, plain notices otherwise.
  List<Widget> _messages(BuildContext context) {
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final station = card.stationName ?? 'your station';
    return [
      switch (card.stage) {
        QueueStage.booked => PageBanner(
          'Not checked in yet. Present ${card.referenceNo ?? 'your reference number'} at the front desk when you arrive.',
          icon: Icons.event_available_outlined,
        ),
        QueueStage.called => PageBanner(
          'Now serving: please proceed to $station.',
          icon: Icons.campaign_outlined,
          color: c.called,
          strong: true,
        ),
        QueueStage.inService => const PageBanner('You are being served.', icon: Icons.medical_services_outlined),
        QueueStage.skipped => PageBanner(
          'Your number was skipped. Please see the station staff.',
          icon: Icons.warning_amber_outlined,
          color: c.skipped,
          strong: true,
        ),
        QueueStage.completed => const PageBanner('Visit completed. Thank you.', icon: Icons.check_circle_outline),
        QueueStage.waiting => const SizedBox.shrink(),
      },
      if (card.isDelayed && (card.stage == QueueStage.waiting || card.stage == QueueStage.booked))
        PageBanner(card.message!, icon: Icons.schedule, color: c.called, strong: true),
      if (card.isPaused)
        const PageBanner('This station is paused. You keep your place.', icon: Icons.pause_circle_outline),
    ];
  }

  String get _headline => switch (card.stage) {
    QueueStage.booked => 'Check in at the front desk',
    QueueStage.inService => 'Being served at ${card.stationName}',
    QueueStage.skipped => 'See the staff at ${card.stationName}',
    QueueStage.completed => 'Visit completed',
    _ => 'Go to ${card.stationName}',
  };

  String? get _subline {
    final n = card.stops.length;
    return switch (card.stage) {
      QueueStage.booked => card.stationName == null ? null : 'Then go to ${card.stationName}',
      QueueStage.completed => n == 0 ? null : 'All $n stations done',
      _ => n == 0 || card.stepNumber == 0 ? null : 'Station ${card.stepNumber} of $n',
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final waitingLike = card.stage == QueueStage.waiting || card.stage == QueueStage.booked;
    final turn = card.isPaused || card.estimatedTurn == null ? 'Not available' : Fmt.time(card.estimatedTurn!);

    final ticket = QueueTicket(
      caption: 'Queue number',
      number: card.queueLabel,
      headline: _headline,
      subline: _subline,
      details: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            StatusPill(
              card.stage == QueueStage.booked ? 'Booked' : Fmt.stepStatus(card.statusKey),
              c.forStatus(card.statusKey),
            ),
            if (card.isPriority) StatusPill('Priority (P)', c.priority),
          ],
        ),
        const SizedBox(height: 12),
        _Detail('Service', card.serviceName),
        if (waitingLike) ...[
          if (card.peopleAhead != null) _Detail('People ahead', '${card.peopleAhead}'),
          if (card.bookedFor != null) _Detail('Booked for', Fmt.time(card.bookedFor!)),
          _Detail('Estimated turn', turn),
        ],
      ],
    );

    final stops = card.stops;
    final steps = Column(
      children: [
        for (final (i, s) in stops.indexed)
          TicketStep(
            number: i + 1,
            name: s.name,
            state: switch (card.stage) {
              QueueStage.booked => 1,
              QueueStage.completed => -1,
              _ => i.compareTo(card.stepNumber - 1),
            },
            last: i == stops.length - 1,
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.person_outline, color: Theme.of(context).colorScheme.secondary),
            const SizedBox(width: 8),
            Expanded(child: Text(card.personName, style: text.headlineSmall)),
          ],
        ),
        const SizedBox(height: 12),
        for (final m in _messages(context)) m,
        LayoutBuilder(
          builder: (context, size) => size.maxWidth >= 720 && stops.isNotEmpty
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: ticket),
                    const SizedBox(width: 48),
                    Expanded(flex: 6, child: steps),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ticket,
                    if (stops.isNotEmpty) ...[const SizedBox(height: 16), steps],
                  ],
                ),
        ),
      ],
    );
  }
}

/// A label and its value on the ticket.
class _Detail extends StatelessWidget {
  const _Detail(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    // The ticket is the inverse surface, so its text must use the inverse colour too.
    final on = Theme.of(context).colorScheme.onInverseSurface;
    final text = Theme.of(context).textTheme.bodyLarge?.copyWith(color: on);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(child: Text(context.tr(label), style: text)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: text?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
