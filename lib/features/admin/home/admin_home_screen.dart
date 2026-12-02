import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/repositories/admin_repository.dart';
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
      final reschedule = await src.rows('appointments', equals: {'needs_reschedule': true});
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
    return AdminPage(
      source: widget.source,
      title: 'Admin',
      subtitle: 'What needs attention, and every admin page.',
      children: [
        if (_failed)
          PageError('The counts could not be loaded. The pages below still work.', onRetry: _load)
        else if (c == null)
          const PageLoading()
        else
          SectionCard(
            title: 'Needs attention',
            children: [
              _Attention('Staff accounts waiting for approval', c['staff']!, Routes.adminStaff),
              _Attention('Possible duplicate patient records', c['duplicates']!, Routes.adminDuplicates),
              _Attention('Data privacy requests to handle', c['requests']!, Routes.adminDataRequests),
              _Attention('Bookings marked Please reschedule', c['reschedule']!, Routes.adminSchedules),
            ],
          ),
        const _Group('Accounts and records', [
          _Tile(
            Icons.badge_outlined,
            'Staff accounts',
            'Approve, set roles and stations, deactivate',
            Routes.adminStaff,
          ),
          _Tile(
            Icons.person_search_outlined,
            'Patient records',
            'Search and correct basic information',
            Routes.adminPatients,
          ),
          _Tile(
            Icons.merge_type,
            'Possible duplicates',
            'Compare and link or clear flagged records',
            Routes.adminDuplicates,
          ),
          _Tile(
            Icons.privacy_tip_outlined,
            'Data privacy requests',
            'Withdraw consent, delete, correct, copy',
            Routes.adminDataRequests,
          ),
        ]),
        const _Group('How the RHU runs', [
          _Tile(
            Icons.medical_services_outlined,
            'Services and routes',
            'Programs and the stations each passes',
            Routes.adminServices,
          ),
          _Tile(Icons.meeting_room_outlined, 'Stations', 'Where patients wait, in order', Routes.adminStations),
          _Tile(
            Icons.event_available_outlined,
            'Schedules and slots',
            'Days, hours, slots, holidays',
            Routes.adminSchedules,
          ),
          _Tile(Icons.list_alt_outlined, 'Lists', 'Priority groups, diagnoses, barangays, purposes', Routes.adminLists),
          _Tile(Icons.tune, 'Settings', 'Booking window, no-show cutoff, recall limit', Routes.adminSettings),
        ]),
        const _Group('Data and oversight', [
          _Tile(
            Icons.science_outlined,
            'Simulated datasets',
            'Weekly counts for possible trends',
            Routes.adminSimulatedData,
          ),
          _Tile(Icons.history, 'Audit log', 'Who changed what, and when', Routes.adminAuditLog),
        ]),
      ],
    );
  }
}

/// One line of the attention list: a count and a link.
class _Attention extends StatelessWidget {
  const _Attention(this.label, this.count, this.route);

  final String label, route;
  final int count;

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
      subtitle: Text(count == 0 ? 'Nothing waiting' : 'Open to review'),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.tiles);

  final String title;
  final List<_Tile> tiles;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: title,
    children: [Wrap(spacing: 12, runSpacing: 12, children: tiles)],
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.title, this.subtitle, this.route);

  final IconData icon;
  final String title, subtitle, route;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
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
