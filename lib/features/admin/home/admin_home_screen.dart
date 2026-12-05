import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/shells/nav_tile.dart';
import '../../../app/shells/staff_shell.dart';
import '../../../app/shells/waiting_counts.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../schedules/schedules_screen.dart';
import '../widgets/admin_page.dart';
import 'today_glance.dart';
import '../../../core/widgets/paragraph.dart';

/// Admin home (Fig. 16, 17). Owner: Jane Arianne A. Gaela.
/// What needs the admin's attention now, and a link to every admin page.
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  /// Null until loaded. Keys: the menu routes of [waitingCounts], and 'reschedule'.
  Map<String, int>? _counts;

  /// The setup steps in the order they depend on each other, each with what is still missing (null when done).
  List<SetupStep> _steps = const [];
  bool _failed = false;

  /// Today's queue at a glance. Read apart from the counts, so one failing never hides the other.
  TodayGlance? _glance;
  bool _glanceFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadGlance();
  }

  Future<void> _loadGlance() async {
    setState(() => _glanceFailed = false);
    try {
      final glance = await loadTodayGlance(widget.source);
      if (mounted) setState(() => _glance = glance);
    } catch (_) {
      if (mounted) setState(() => _glanceFailed = true);
    }
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final src = widget.source;
      // The same numbers as beside the pages in the menu.
      final waiting = await waitingCounts(src);
      // Only bookings still booked for today or later that nobody has phoned yet; Schedules and slots lists them all.
      final reschedule = (await bookingsToReschedule(src)).where(notCalledYet).length;
      final steps = await setupSteps(src);
      if (!mounted) return;
      setState(() {
        _steps = steps;
        _counts = {...waiting, 'reschedule': reschedule};
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// True while a step before online booking is missing (all but the last, confirming with the RHU).
  bool get _bookingBlocked => _steps.take(_steps.length - 1).any((s) => s.missing != null);

  @override
  Widget build(BuildContext context) {
    final c = _counts;
    // On a wide screen the side menu already lists the admin pages; repeating them here was only noise.
    // On a phone the menu is a drawer, so every tile stays.
    final menuShown = MediaQuery.sizeOf(context).width >= navWidth(context, 1080);
    return AdminPage(
      source: widget.source,
      title: 'Admin home',
      subtitle: 'What needs attention. The admin pages are in the menu.',
      children: [
        if (_failed)
          PageError('The counts could not be loaded. The admin pages still work.', onRetry: _load)
        else if (c == null)
          const PageLoading()
        else ...[
          // Only while something is missing: a first-time admin sees what to set up, and in what order. It comes
          // first while patients cannot book yet; after that the daily list comes first.
          if (_bookingBlocked) _SetupCard(_steps),
          _GlanceCard(glance: _glance, failed: _glanceFailed, onRefresh: _loadGlance),
          SectionCard(
            title: 'Needs attention',
            children: [
              _Attention('Staff accounts waiting for approval', c[Routes.adminStaff]!, Routes.adminStaff),
              // These two pages are under Records in the menu; the line says so, so the jump is expected.
              _Attention(
                'Possible duplicate patient records',
                c[Routes.adminDuplicates]!,
                Routes.adminDuplicates,
                waiting: 'Open to review. Under Records in the menu.',
              ),
              _Attention(
                'Data privacy requests to handle',
                c[Routes.adminDataRequests]!,
                Routes.adminDataRequests,
                waiting: 'Open to review, oldest first. Under Records in the menu.',
              ),
              // The patients pick the new time themselves; the RHU phones those who may not check, then marks it.
              _Attention(
                'Bookings to reschedule, patient not called yet',
                c['reschedule']!,
                Routes.adminSchedules,
                waiting: 'Call each patient, then Mark called.',
              ),
            ],
          ),
          if (!_bookingBlocked && _steps.any((s) => s.missing != null)) _SetupCard(_steps),
        ],
        // On a wide screen the side menu already lists every page (the Records pages with their counts), so tiles
        // here would be a third link to the same page. On a phone the menu is a drawer, so the tiles stay, in the
        // same groups as the menu, so a link here never lands somewhere unexpected.
        if (!menuShown) ...[
          const _Group('Admin pages', null, [
            _Tile(Routes.adminStaff, 'Approve, set roles and stations, deactivate'),
            _Tile(Routes.adminServices, 'Programs and the stations each passes'),
            _Tile(Routes.adminStations, 'Where patients wait, in order'),
            _Tile(Routes.adminSchedules, 'Days, hours, slots, holidays'),
            _Tile(Routes.adminLists, 'Priority groups, diagnoses, barangays, purposes'),
            _Tile(Routes.adminSettings, 'Booking window, no-show cutoff, recall limit'),
            _Tile(Routes.adminSimulatedData, 'Weekly counts for possible trends'),
          ]),
          const _Group('Records', 'These pages are under Records in the menu.', [
            _Tile(Routes.adminPatients, 'Search and correct basic information'),
            _Tile(Routes.adminDuplicates, 'Compare and link or clear flagged records'),
            _Tile(Routes.adminDataRequests, 'Withdraw consent, delete, correct, copy'),
            _Tile(Routes.adminAuditLog, 'Who changed what, and when'),
          ]),
        ],
      ],
    );
  }
}

/// The queue right now: how many wait, the longest wait, who is being served, how many finished, and which
/// stations are paused. Counts and minutes only. The Refresh button reads it again.
class _GlanceCard extends StatelessWidget {
  const _GlanceCard({required this.glance, required this.failed, required this.onRefresh});

  final TodayGlance? glance;
  final bool failed;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final g = glance;
    return SectionCard(
      title: 'Today at a glance',
      action: TextButton.icon(onPressed: onRefresh, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
      children: [
        if (failed && g == null)
          const Text("Today's queue could not be read. Press Refresh to try again.")
        else if (g == null)
          const PageLoading()
        else ...[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Figure('Waiting now', '${g.waiting}'),
              _Figure('Longest wait', g.longestWaitMinutes == null ? 'None' : '${g.longestWaitMinutes} min'),
              _Figure('Being served', '${g.beingServed}'),
              _Figure('Finished today', '${g.finished} of ${g.arrived}'),
            ],
          ),
          const SizedBox(height: 8),
          if (g.pausedStations.isEmpty)
            const Text('No station is paused.')
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.pause_circle_outline),
              title: Text('Paused: ${g.pausedStations.join(', ')}'),
              subtitle: const Text('Patients wait while a station is paused. Open Stations.'),
              onTap: () => context.go(Routes.adminStations),
            ),
        ],
      ],
    );
  }
}

/// One number with its name under it.
class _Figure extends StatelessWidget {
  _Figure(this.label, this.value) : super(key: ValueKey('glance:$label'));

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 140),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value, style: text.headlineSmall),
            Paragraph(label, style: text.bodyMedium),
          ],
        ),
      ),
    );
  }
}

/// One line of the attention list: a count and a link.
class _Attention extends StatelessWidget {
  const _Attention(this.label, this.count, this.route, {this.waiting = 'Open to review'});

  final String label, route;
  final int count;

  /// The line under a count above zero.
  final String waiting;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => context.go(route),
      leading: CircleAvatar(
        backgroundColor: count == 0 ? scheme.surfaceContainerHighest : scheme.primary,
        foregroundColor: count == 0 ? scheme.onSurfaceVariant : scheme.onPrimary,
        child: Text('$count'),
      ),
      title: Text(label, style: text.titleMedium),
      subtitle: Text(count == 0 ? 'Nothing waiting' : waiting),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}

/// One setup step on Admin home: its page, its words, and what is still missing (null when done).
/// A step done on several pages, like confirming values with the RHU, lists them in [pages]: each with its
/// menu route and what is still open there. The step then opens the first of them.
class SetupStep {
  const SetupStep(this.route, this.title, this.missing, {this.pages = const []});
  final String route, title;
  final String? missing;
  final List<(String route, String open)> pages;
}

/// The setup an RHU needs before patients can book, in the order each step needs the one before it.
Future<List<SetupStep>> setupSteps(AdminSource src) async {
  final [stations, services, routes, hours, schedules, slots, groups, settings] = await Future.wait([
    for (final t in [
      'stations',
      'services',
      'service_stations',
      'rhu_hours',
      'service_schedules',
      'schedule_slots',
      'priority_groups',
      'system_settings',
    ])
      src.rows(t),
  ]);
  bool active(DbRow r) => r['is_active'] == true;
  // A route whose stations are all switched off is no route: the visit could not be queued anywhere.
  final noRoute = [
    for (final s in services.where(active))
      if (!routes.any(
        (r) => r['service_id'] == s['service_id'] && stations.any((st) => st['station_id'] == r['station_id'] && active(st)),
      ))
        '${s['name']}',
  ];
  final days = {for (final h in hours) '${h['weekday']}'}.length;
  // Every value that waits for RHU Luisiana's word, by the page it is confirmed on.
  int open(List<DbRow> rows) => rows.where((r) => r['status'] != 'confirmed').length;
  String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
  final toConfirm = <(String, String)>[
    if (open(services) > 0) (Routes.adminServices, count(open(services), 'service', 'services')),
    if (open(stations) > 0) (Routes.adminStations, count(open(stations), 'station', 'stations')),
    if (open(groups) > 0) (Routes.adminLists, count(open(groups), 'priority group', 'priority groups')),
    if (open(settings) > 0) (Routes.adminSettings, count(open(settings), 'setting', 'settings')),
  ];
  return [
    SetupStep(
      Routes.adminStations,
      'Stations',
      stations.any(active) ? null : 'No station yet. Add where patients wait.',
    ),
    SetupStep(
      Routes.adminServices,
      'Services and their routes',
      !services.any(active)
          ? 'No service yet.'
          : noRoute.isEmpty
          ? null
          : 'No route with an active station yet: ${noRoute.join(', ')}.',
    ),
    SetupStep(Routes.adminSchedules, 'RHU hours', days >= 7 ? null : '${7 - days} of 7 days have no hours yet.'),
    SetupStep(
      Routes.adminSchedules,
      'Weekly schedules',
      schedules.any(active) ? null : 'No weekly schedule yet. Add one day, then Copy to days.',
    ),
    SetupStep(
      Routes.adminSchedules,
      'Online time slots',
      slots.any(active) ? null : 'No slot yet, so nobody can book online. Use Make slots on a schedule.',
    ),
    SetupStep(
      toConfirm.firstOrNull?.$1 ?? Routes.adminServices,
      'Confirm the values with RHU Luisiana',
      toConfirm.isEmpty ? null : 'Still to confirm: ${toConfirm.map((p) => p.$2).join(', ')}.',
      pages: toConfirm,
    ),
  ];
}

/// "Setting up": the steps still to do, in order, each with what is missing and a link to its page. The steps
/// already done are one line, so a nearly set-up RHU sees one short card.
class _SetupCard extends StatelessWidget {
  const _SetupCard(this.steps);

  final List<SetupStep> steps;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final done = [
      for (final s in steps)
        if (s.missing == null) s.title,
    ];
    return SectionCard(
      title: 'Setting up',
      children: [
        Paragraph(
          'In this order: each step needs the one before it. This card goes away when all are done.',
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        if (done.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: Icon(Icons.check_circle, color: scheme.primary, size: 20)),
              const SizedBox(width: 8),
              Expanded(child: Paragraph('Done: ${done.join(', ')}.', style: text.bodyMedium)),
            ],
          ),
        ],
        const SizedBox(height: 4),
        for (final (i, step) in steps.indexed)
          if (step.missing != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              // A step on several pages has a link to each instead, so no page is out of reach.
              onTap: step.pages.length > 1 ? null : () => context.go(step.route),
              leading: CircleAvatar(
                radius: 14,
                backgroundColor: scheme.surfaceContainerHighest,
                foregroundColor: scheme.onSurface,
                child: Text('${i + 1}', style: text.labelLarge),
              ),
              title: Text(step.title, style: text.titleMedium),
              subtitle: step.pages.length > 1
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(step.missing!),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final (route, open) in step.pages)
                              TextButton.icon(
                                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                                onPressed: () => context.go(route),
                                icon: const Icon(Icons.arrow_forward, size: 18),
                                label: Text('${staffNavItem(route).label}: $open'),
                              ),
                          ],
                        ),
                      ],
                    )
                  : Text(step.missing!),
              trailing: step.pages.length > 1 ? null : const Icon(Icons.chevron_right),
            ),
      ],
    );
  }
}

/// A titled card of page links, in rows of equal tiles: as many as fit, each row as tall as its tallest tile.
class _Group extends StatelessWidget {
  const _Group(this.title, this.note, this.tiles);

  final String title;
  final String? note;
  final List<_Tile> tiles;

  static const _gap = 12.0, _least = 240.0;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: title,
    children: [
      if (note != null) ...[
        Paragraph(
          note!,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
      ],
      LayoutBuilder(
        builder: (context, box) {
          final across = ((box.maxWidth + _gap) / (_least + _gap)).floor().clamp(1, tiles.length);
          final width = (box.maxWidth - _gap * (across - 1)) / across;
          return Column(
            children: [
              for (var i = 0; i < tiles.length; i += across)
                Padding(
                  padding: EdgeInsets.only(bottom: i + across < tiles.length ? _gap : 0),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var j = i; j < i + across; j++) ...[
                          if (j > i) const SizedBox(width: _gap),
                          SizedBox(width: width, child: j < tiles.length ? tiles[j] : null),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

/// A link to one admin page, with the menu's label and icon.
class _Tile extends StatelessWidget {
  const _Tile(this.route, this.subtitle);

  final String route, subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final item = staffNavItem(route);
    final icon = item.icon, title = item.label;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.all(16),
        minimumSize: const Size(0, 88),
      ),
      onPressed: () => context.go(route),
      child: Row(
        children: [
          Icon(icon, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: text.titleMedium),
                Paragraph(subtitle, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
