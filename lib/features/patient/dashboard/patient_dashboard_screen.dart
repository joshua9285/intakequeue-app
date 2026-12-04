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
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/my_queue_repository.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../widgets/my_queue_words.dart';
import '../widgets/slot_picker.dart' show dayLabel;

/// Patient home (Fig. 3, 4, 5). Owner: Jane Arianne A. Gaela.
///
/// Everything the account holder needs today on one page: a greeting, "please reschedule" alerts,
/// today's queue (live, from My queue), the next appointment of each family member, and the main buttons.
/// No text messages are sent anywhere in the system, so everything shows here.
class PatientDashboardScreen extends StatefulWidget {
  const PatientDashboardScreen({super.key, required this.portal, required this.myQueue});

  final PatientPortalSource portal;
  final MyQueueSource myQueue;

  @override
  State<PatientDashboardScreen> createState() => _PatientDashboardScreenState();
}

class _PatientDashboardScreenState extends State<PatientDashboardScreen> {
  List<Person>? _people;
  List<AppointmentItem>? _appointments;
  String? _error;
  int? _onlyPerson; // Family switcher: null means everyone.

  StreamSubscription<MyQueueSnapshot>? _queueSub;
  MyQueueSnapshot? _queue;
  bool _queueDown = false;

  @override
  void initState() {
    super.initState();
    _load();
    _queueSub = widget.myQueue.watch().listen(
      (s) => setState(() {
        _queue = s;
        _queueDown = false;
      }),
      onError: (_) => setState(() => _queueDown = true),
    );
  }

  @override
  void dispose() {
    _queueSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final results = await Future.wait([widget.portal.family(), widget.portal.appointments()]);
      if (!mounted) return;
      setState(() {
        _people = results[0] as List<Person>;
        _appointments = results[1] as List<AppointmentItem>;
      });
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Your home page could not be loaded. Check your internet connection.');
    }
  }

  /// The earliest upcoming booking of each person (or of the chosen one).
  List<AppointmentItem> _nextPerMember() {
    final upcoming = [
      for (final a in _appointments ?? const <AppointmentItem>[])
        if (a.isUpcoming && (_onlyPerson == null || a.patientId == _onlyPerson)) a,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final seen = <int>{};
    return [
      for (final a in upcoming)
        if (seen.add(a.patientId)) a,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final people = _people;
    final holder = people?.where((p) => p.isHolder).firstOrNull;
    final next = _nextPerMember();
    final needMove = [
      for (final a in _appointments ?? const <AppointmentItem>[])
        if (a.needsReschedule && a.canChange) a,
    ];
    final wide = MediaQuery.sizeOf(context).width >= 1000;

    final today = _Today(snapshot: _queue, down: _queueDown);
    final upcoming = _Upcoming(
      items: next,
      empty: _appointments?.isEmpty ?? true,
      filter: _switcher(people ?? const []),
    );

    return PatientPage(
      title: holder == null ? 'Hello' : 'Hello, ${holder.firstName}',
      subtitle: context.tr('Your visits and queue number, all in one place.'),
      sample: widget.portal.isSample,
      action: FilledButton.icon(
        onPressed: () => context.go(Routes.patientBook),
        icon: const Icon(Icons.event_available_outlined),
        label: Text(context.tr('Book an appointment')),
      ),
      children: [
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (people == null || _appointments == null)
          const PageLoading()
        else ...[
          for (final a in needMove)
            // Amber, not red: the RHU moved the visit, the patient did nothing wrong.
            PageBanner(
              context.tr('The RHU had to move a visit: {serviceName} for {personName}. Please choose a new day or time.', {
                'serviceName': a.serviceName,
                'personName': a.personName,
              }),
              icon: Icons.edit_calendar_outlined,
              strong: true,
              color: colors.called,
              action: FilledButton.icon(
                onPressed: () => context.go(Routes.patientAppointments),
                icon: const Icon(Icons.edit_calendar_outlined),
                label: Text(context.tr('Reschedule')),
              ),
            ),
          const SizedBox(height: 8),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 7, child: today),
                const SizedBox(width: 40),
                Expanded(
                  flex: 5,
                  child: upcoming,
                ),
              ],
            )
          else ...[
            today,
            const SizedBox(height: 32),
            upcoming,
          ],
          const SizedBox(height: 40),
          const _Links(),
          const SizedBox(height: 16),
          Text(
            context.tr('No text messages are sent. Everything shows on this page and on My queue.'),
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }

  /// Whose appointments are listed. Only when there is more than one person.
  List<Widget> _switcher(List<Person> people) => [
    if (people.length > 1) ...[
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(context.tr('Everyone')),
            selected: _onlyPerson == null,
            onSelected: (_) => setState(() => _onlyPerson = null),
          ),
          for (final p in people)
            ChoiceChip(
              label: Text(p.firstName),
              selected: _onlyPerson == p.id,
              onSelected: (_) => setState(() => _onlyPerson = p.id),
            ),
        ],
      ),
      const SizedBox(height: 8),
    ],
  ];
}

/// The title of a part of the page.
class _PartTitle extends StatelessWidget {
  const _PartTitle(this.title, {this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Semantics(header: true, child: Text(context.tr(title), style: Theme.of(context).textTheme.titleLarge)),
          ?action,
        ],
      ),
    ),
  );
}

/// Today's ticket of each person who has a visit or a booking today (live, same data as My queue).
class _Today extends StatelessWidget {
  const _Today({required this.snapshot, required this.down});

  final MyQueueSnapshot? snapshot;
  final bool down;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cards = snapshot?.cards ?? const <MyQueueCard>[];
    Widget note(IconData icon, String words) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          ExcludeSemantics(child: Icon(icon, size: 32, color: Theme.of(context).colorScheme.secondary)),
          const SizedBox(width: 16),
          Expanded(child: Text(context.tr(words), style: text.bodyLarge)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PartTitle('My queue today'),
        if (snapshot == null && !down)
          const SkeletonBlock(height: 220)
        else if (snapshot == null)
          note(Icons.cloud_off_outlined, 'Your live queue could not be loaded. Open My queue to try again.')
        else if (cards.isEmpty)
          note(
            Icons.confirmation_number_outlined,
            'No visit today. Your next booking is under Upcoming appointments.',
          )
        else
          for (final (i, c) in cards.indexed) ...[
            if (i > 0) const SizedBox(height: 20),
            _Ticket(c),
          ],
      ],
    );
  }
}

class _Ticket extends StatelessWidget {
  const _Ticket(this.card);

  final MyQueueCard card;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final on = text.bodyLarge?.copyWith(color: scheme.onInverseSurface);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.stage == QueueStage.called)
          PageBanner(
            'Now serving: please proceed to ${c.stationName ?? 'your station'}.',
            icon: Icons.campaign_outlined,
            strong: true,
            color: colors.called,
          )
        else if (c.stage == QueueStage.skipped)
          PageBanner(
            'Your number was skipped. Please see the station staff.',
            icon: Icons.report_problem_outlined,
            strong: true,
            color: colors.skipped,
          ),
        QueueTicket(
          caption: c.personName,
          number: c.queueLabel,
          headline: c.headline,
          subline: c.subline,
          details: [
            StatusPill(_stageLabel(c), c.isPriority ? colors.priority : colors.forStatus(c.statusKey)),
            const SizedBox(height: 12),
            Text(c.serviceName, style: on),
            if (c.stage == QueueStage.booked)
              Text(
                context.tr('Present ${c.referenceNo ?? 'your reference number'} at the front desk when you arrive.'),
                style: on,
              ),
            if (c.estimatedTurn != null && (c.stage == QueueStage.waiting || c.stage == QueueStage.booked))
              Text(
                context.tr('Estimated turn {v}', {'v': Fmt.time(c.estimatedTurn!)}),
                style: on?.copyWith(fontWeight: FontWeight.w700),
              ),
          ],
          footer: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.onInverseSurface,
              foregroundColor: scheme.inverseSurface,
            ),
            onPressed: () => context.go(Routes.patientQueue),
            icon: const Icon(Icons.arrow_forward),
            label: Text(context.tr('View my queue')),
          ),
        ),
      ],
    );
  }

  static String _stageLabel(MyQueueCard c) => switch (c.stage) {
    QueueStage.booked => 'Booked',
    QueueStage.waiting => c.isPaused ? 'Paused' : 'Waiting',
    QueueStage.called => 'Called',
    QueueStage.inService => 'In service',
    QueueStage.skipped => 'Skipped',
    QueueStage.completed => 'Completed',
  };
}

/// The next appointment of each family member, the day first.
class _Upcoming extends StatelessWidget {
  const _Upcoming({required this.items, required this.empty, required this.filter});

  final List<AppointmentItem> items;
  final bool empty;

  /// The family switcher, under the title.
  final List<Widget> filter;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PartTitle(
          'Upcoming appointments',
          action: TextButton(
            onPressed: () => context.go(Routes.patientAppointments),
            child: Text(context.tr('See all')),
          ),
        ),
        ...filter,
        if (items.isEmpty)
          Text(
            empty ? context.tr('No appointments yet.') : context.tr('No upcoming appointments.'),
            style: text.bodyLarge,
          )
        else
          for (final (i, a) in items.indexed) ...[
            if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
            _AppointmentRow(a),
          ],
      ],
    );
  }
}

class _AppointmentRow extends StatelessWidget {
  const _AppointmentRow(this.a);

  final AppointmentItem a;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    return InkWell(
      onTap: () => context.go(Routes.patientAppointments),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // A calendar leaf: found at a glance, read out in full by the line beside it.
            ExcludeSemantics(
              child: Container(
                width: 64,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
                child: Column(
                  children: [
                    Text(
                      '${a.date.day}',
                      textScaler: TextScaler.noScaling,
                      style: text.headlineMedium?.copyWith(height: 1.1, color: scheme.onPrimaryContainer),
                    ),
                    Text(
                      context.tr(Fmt.date(a.date).split(' ')[1]),
                      textScaler: TextScaler.noScaling,
                      style: text.bodyMedium?.copyWith(height: 1.1, color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.serviceName, style: text.titleMedium),
                  Text('${a.personName} · ${dayLabel(a.date)}, ${Fmt.clock(a.startsAt)}', style: text.bodyLarge),
                  Text(
                    context.tr('Reference {number}', {'number': a.referenceNo}),
                    style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  StatusPill(a.statusLabel, colors.forStatus(a.colourKey)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The other pages, each with what it is for.
class _Links extends StatelessWidget {
  const _Links();

  static const _links = [
    (
      Icons.event_note_outlined,
      'My appointments',
      'See, reschedule or cancel your bookings.',
      Routes.patientAppointments,
    ),
    (Icons.family_restroom, 'Family', 'Add your child or a family member you book for.', Routes.patientFamily),
    (Icons.history, 'Past visits', 'Dates and services of your finished visits.', Routes.patientVisits),
    (
      Icons.privacy_tip_outlined,
      'Privacy requests',
      'Ask to see, correct or delete your information.',
      Routes.patientPrivacy,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PartTitle('What do you want to do?'),
        Material(
          color: scheme.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: Column(
            children: [
              for (final (i, (icon, title, note, route)) in _links.indexed) ...[
                if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
                InkWell(
                  onTap: () => context.go(route),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        Icon(icon, size: 28, color: scheme.secondary),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(context.tr(title), style: text.titleMedium),
                              Text(
                                context.tr(note),
                                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
