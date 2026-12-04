import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/shells/nav_tile.dart';
import '../../../app/shells/staff_shell.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
import '../schedules/schedules_screen.dart';
import '../widgets/admin_page.dart';

/// Admin home (Fig. 16, 17). Owner: Jane Arianne A. Gaela.
/// What needs the admin's attention now, and a link to every admin page.
class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  /// Null until loaded. Keys: staff, duplicates, requests, reschedule.
  Map<String, int>? _counts;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final src = widget.source;
      final staff = await src.rows('staff_profiles', equals: {'approval_status': 'pending'});
      final dups = await src.rows('patient_duplicate_flags', equals: {'status': 'open'});
      final requests = await src.rows('data_privacy_requests');
      // Only bookings still booked for today or later; Schedules and slots lists the same ones.
      final reschedule = await bookingsToReschedule(src);
      if (!mounted) return;
      setState(() {
        _counts = {
          'staff': staff.length,
          'duplicates': dups.length,
          'requests': requests.where((r) => r['status'] == 'received' || r['status'] == 'identity_verified').length,
          'reschedule': reschedule.length,
        };
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _counts;
    // On a wide screen the side menu already lists the admin pages; repeating them here was only noise.
    // The Records pages sit under another menu, so their shortcuts stay. On a phone the menu is a drawer,
    // so every tile stays.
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
        else
          SectionCard(
            title: 'Needs attention',
            children: [
              _Attention('Staff accounts waiting for approval', c['staff']!, Routes.adminStaff),
              _Attention('Possible duplicate patient records', c['duplicates']!, Routes.adminDuplicates),
              _Attention('Data privacy requests to handle', c['requests']!, Routes.adminDataRequests),
              // Read-only list: the patients pick the new time themselves.
              _Attention(
                'Bookings marked Please reschedule',
                c['reschedule']!,
                Routes.adminSchedules,
                waiting: 'See the list. Patients pick a new time.',
              ),
            ],
          ),
        // The same groups as the menu, so a link here never lands somewhere unexpected.
        if (!menuShown)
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
          _Tile(Routes.adminDataRequests, 'Withdraw consent, erase, correct, copy'),
          _Tile(Routes.adminAuditLog, 'Who changed what, and when'),
        ]),
      ],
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

class _Group extends StatelessWidget {
  const _Group(this.title, this.note, this.tiles);

  final String title;
  final String? note;
  final List<_Tile> tiles;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: title,
    children: [
      if (note != null) ...[
        Text(
          note!,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
      ],
      Wrap(spacing: 12, runSpacing: 12, children: tiles),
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
    return SizedBox(
      width: 260,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.all(16),
          minimumSize: const Size(260, 88),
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
                  Text(subtitle, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
