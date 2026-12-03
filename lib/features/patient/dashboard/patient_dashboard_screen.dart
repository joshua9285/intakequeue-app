import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/my_queue.dart';
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/my_queue_repository.dart';
import '../../../data/repositories/patient_portal_repository.dart';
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
    final wide = MediaQuery.sizeOf(context).width >= 840;

    final today = _TodayCard(snapshot: _queue, down: _queueDown);
    final upcoming = _UpcomingCard(items: next, empty: _appointments?.isEmpty ?? true);

    return PatientPage(
      title: holder == null ? 'Hello' : 'Hello, ${holder.firstName}',
      subtitle: context.tr('Your visits and queue number, all in one place.'),
      sample: widget.portal.isSample,
      children: [
        if (_error != null)
          PageError(_error!, onRetry: _load)
        else if (people == null || _appointments == null)
          const PageLoading()
        else ...[
          for (final a in needMove)
            PageBanner(
              'The RHU changed a schedule: ${a.referenceNo} (${a.serviceName}, ${a.personName}). Please reschedule.',
              icon: Icons.warning_amber,
              strong: true,
              color: colors.skipped,
              action: FilledButton.tonal(
                onPressed: () => context.go(Routes.patientAppointments),
                child: Text(context.tr('Reschedule')),
              ),
            ),
          if (people.length > 1) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(context.tr('Everyone'), style: TextStyle(fontSize: 16)),
                  selected: _onlyPerson == null,
                  onSelected: (_) => setState(() => _onlyPerson = null),
                ),
                for (final p in people)
                  ChoiceChip(
                    label: Text(p.firstName, style: const TextStyle(fontSize: 16)),
                    selected: _onlyPerson == p.id,
                    onSelected: (_) => setState(() => _onlyPerson = p.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: today),
                const SizedBox(width: 16),
                Expanded(child: upcoming),
              ],
            )
          else ...[
            today,
            upcoming,
          ],
          SectionCard(
            title: context.tr('Quick links'),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    onPressed: () => context.go(Routes.patientBook),
                    icon: const Icon(Icons.event_available_outlined),
                    label: Text(context.tr('Book an appointment')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go(Routes.patientAppointments),
                    icon: const Icon(Icons.event_note_outlined),
                    label: Text(context.tr('My appointments')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go(Routes.patientFamily),
                    icon: const Icon(Icons.family_restroom),
                    label: Text(context.tr('Family')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go(Routes.patientVisits),
                    icon: const Icon(Icons.history),
                    label: Text(context.tr('Past visits')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go(Routes.patientPrivacy),
                    icon: const Icon(Icons.privacy_tip_outlined),
                    label: Text(context.tr('Privacy requests')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                context.tr('No text messages are sent. Everything shows on this page and on My queue.'),
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Today's queue for each person who has a visit or a booking today (live, same data as My queue).
class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.snapshot, required this.down});

  final MyQueueSnapshot? snapshot;
  final bool down;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final cards = snapshot?.cards ?? const <MyQueueCard>[];
    return SectionCard(
      title: context.tr('My queue today'),
      children: [
        if (snapshot == null && !down)
          const Center(
            child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()),
          )
        else if (snapshot == null)
          Text(context.tr('Your live queue could not be loaded. Open My queue to try again.'), style: text.bodyLarge)
        else if (cards.isEmpty)
          Text(context.tr('No visit today. Your next booking is listed on the right.'), style: text.bodyLarge)
        else
          for (final c in cards) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(c.queueLabel, style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
                StatusPill(_stageLabel(c), c.isPriority ? colors.priority : colors.forStatus(c.statusKey)),
              ],
            ),
            Text('${c.personName} · ${c.serviceName}', style: text.bodyLarge),
            const SizedBox(height: 8),
            if (c.stage == QueueStage.booked)
              PageBanner(
                'Present ${c.referenceNo ?? 'your reference number'} at the front desk when you arrive.',
                icon: Icons.event_available_outlined,
              )
            else if (c.stage == QueueStage.called)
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
              )
            else if (c.stationName != null && c.stage != QueueStage.completed)
              Text(
                context.tr('Go to {station}', {'station': c.stationName}) +
                    (c.stepNumber > 0
                        ? ' · ${context.tr('Station {number} of {total}', {'number': c.stepNumber, 'total': c.stops.length})}'
                        : ''),
                style: text.titleMedium,
              ),
            if (c.estimatedTurn != null && (c.stage == QueueStage.waiting || c.stage == QueueStage.booked))
              Text(
                context.tr('Estimated turn {v}', {'v': Fmt.time(c.estimatedTurn!)}),
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            const SizedBox(height: 12),
          ],
        if (snapshot != null && cards.isNotEmpty)
          FilledButton(onPressed: () => context.go(Routes.patientQueue), child: Text(context.tr('View my queue'))),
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

/// The next appointment of each family member.
class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({required this.items, required this.empty});

  final List<AppointmentItem> items;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    return SectionCard(
      title: context.tr('Upcoming appointments'),
      action: TextButton(onPressed: () => context.go(Routes.patientAppointments), child: Text(context.tr('See all'))),
      children: [
        if (items.isEmpty)
          Text(empty ? context.tr('No appointments yet.') : context.tr('No upcoming appointments.'), style: text.bodyLarge)
        else
          for (final a in items)
            InkWell(
              onTap: () => context.go(Routes.patientAppointments),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(a.serviceName, style: text.titleMedium),
                        Text('${a.personName} · ${dayLabel(a.date)}, ${Fmt.clock(a.startsAt)}', style: text.bodyLarge),
                        Text(
                          context.tr('Reference {referenceNo}', {'referenceNo': a.referenceNo}),
                          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    StatusPill(a.statusLabel, colors.forStatus(a.colourKey)),
                  ],
                ),
              ),
            ),
        if (items.isEmpty) ...[
          const SizedBox(height: 8),
          FilledButton(onPressed: () => context.go(Routes.patientBook), child: Text(context.tr('Book an appointment'))),
        ],
      ],
    );
  }
}
