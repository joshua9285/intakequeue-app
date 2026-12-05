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
import '../widgets/my_queue_words.dart';
import '../../../core/widgets/paragraph.dart';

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
    return PatientPage(
      title: 'My queue',
      children: [
        // Says whether the numbers are live, before the numbers.
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              ExcludeSemantics(
                child: Icon(
                  snapshot == null || _reconnecting ? Icons.sync_problem_outlined : Icons.sync,
                  color: _reconnecting ? colors.skipped : scheme.secondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Paragraph(
                  snapshot == null ? context.tr('Connecting to your queue…') : status.line,
                  style: text.bodyLarge?.copyWith(
                    color: _reconnecting ? colors.skipped : scheme.onSurfaceVariant,
                    fontWeight: _reconnecting ? FontWeight.w700 : null,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (snapshot == null)
          const PageLoading()
        else if (snapshot.cards.isEmpty)
          const _NoVisit()
        else
          for (final (i, card) in snapshot.cards.indexed) ...[
            if (i > 0) ...[
              const SizedBox(height: 16),
              Divider(color: scheme.outlineVariant),
              const SizedBox(height: 16),
            ],
            _PersonCard(card: card),
          ],
        const SizedBox(height: 24),
        Paragraph(
          context.tr('Updates by itself. Estimates can change.'),
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.confirmation_number_outlined, size: 48, color: scheme.secondary),
          const SizedBox(height: 16),
          Text(context.tr('No visit today'), style: text.headlineSmall),
          const SizedBox(height: 4),
          Paragraph(context.tr('You have no appointment or visit at the RHU today.'), style: text.bodyLarge),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => context.go(Routes.patientBook),
            icon: const Icon(Icons.event_available_outlined),
            label: Text(context.tr('Book an appointment')),
          ),
        ],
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

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final waitingLike = card.stage == QueueStage.waiting || card.stage == QueueStage.booked;
    final turn = card.isPaused || card.estimatedTurn == null ? 'Not available' : Fmt.time(card.estimatedTurn!);

    final ticket = QueueTicket(
      caption: 'Queue number',
      number: card.queueLabel,
      headline: card.headline,
      subline: card.subline,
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
        if (waitingLike) ...[
          const SizedBox(height: 20),
          // The two answers people ask for, side by side and large.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (card.peopleAhead != null) ...[
                Expanded(child: _Fact('People ahead', '${card.peopleAhead}')),
                const SizedBox(width: 16),
              ],
              Expanded(child: _Fact('Estimated turn', turn)),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _Detail('Service', card.serviceName),
        // The estimate from booking only when it differs from the estimated turn, so the person sees the time moved.
        if (waitingLike && card.bookedFor != null && Fmt.time(card.bookedFor!) != turn)
          _Detail('Estimate when booked', Fmt.time(card.bookedFor!)),
      ],
    );

    final stops = card.stops;
    int stateOf(int i) => switch (card.stage) {
      QueueStage.booked => 1,
      QueueStage.completed => -1,
      _ => i.compareTo(card.stepNumber - 1),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(card.personName, style: text.headlineSmall)),
        const SizedBox(height: 12),
        for (final m in _messages(context)) m,
        LayoutBuilder(
          builder: (context, size) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ticket,
              if (stops.isNotEmpty) const SizedBox(height: 24),
              // Stations across the page when there is room, down the page on a phone.
              if (size.maxWidth >= 760 * MediaQuery.textScalerOf(context).scale(16) / 16)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, s) in stops.indexed)
                      Expanded(
                        child: TicketTrackStep(
                          number: i + 1,
                          name: s.name,
                          state: stateOf(i),
                          last: i == stops.length - 1,
                        ),
                      ),
                  ],
                )
              else
                for (final (i, s) in stops.indexed)
                  TicketStep(number: i + 1, name: s.name, state: stateOf(i), last: i == stops.length - 1),
            ],
          ),
        ),
      ],
    );
  }
}

/// A large answer on the ticket with its question above it.
class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label, value;

  @override
  Widget build(BuildContext context) {
    // The ticket is the inverse surface, so its text must use the inverse colour too.
    final on = Theme.of(context).colorScheme.onInverseSurface;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Paragraph(context.tr(label), style: text.bodyLarge?.copyWith(color: on)),
        Text(
          context.tr(value),
          style: text.headlineSmall?.copyWith(
            color: on,
            height: 1.2,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// A label and its value on the ticket, on one line.
class _Detail extends StatelessWidget {
  const _Detail(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final on = Theme.of(context).colorScheme.onInverseSurface;
    final text = Theme.of(context).textTheme.bodyLarge?.copyWith(color: on);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Same two columns as the answers above, so the values line up.
          Expanded(child: Text(context.tr(label), style: text)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value, style: text?.copyWith(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
