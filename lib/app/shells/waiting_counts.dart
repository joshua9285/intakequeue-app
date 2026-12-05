import 'package:material_ui/material_ui.dart';

import '../../data/repositories/admin_repository.dart';
import '../routes.dart';

/// True for a data privacy request that still waits for the admin: received, or identity verified.
bool isOpenPrivacyRequest(DbRow r) => r['status'] == 'received' || r['status'] == 'identity_verified';

/// Work waiting for an admin, by the menu page it is done on. Admin home shows the same numbers.
Future<Map<String, int>> waitingCounts(AdminSource src) async {
  final [staff, duplicates, requests] = await Future.wait([
    src.rows('staff_profiles', equals: const {'approval_status': 'pending'}),
    src.rows('patient_duplicate_flags', equals: const {'status': 'open'}),
    src.rows('data_privacy_requests'),
  ]);
  return {
    Routes.adminStaff: staff.length,
    Routes.adminDuplicates: duplicates.length,
    Routes.adminDataRequests: requests.where(isOpenPrivacyRequest).length,
  };
}

/// The counts beside the menu pages, read again on each page change and after an admin page saves.
/// A failed read keeps the last counts: the menu still works without them.
class WaitingCounts extends ChangeNotifier {
  WaitingCounts(this.source);

  final AdminSource source;
  Map<String, int> _counts = const {};
  bool _disposed = false;

  /// How many wait on the page of [route]; 0 when none or not read yet.
  int of(String route) => _counts[route] ?? 0;

  Future<void> refresh() async {
    try {
      final counts = await waitingCounts(source);
      if (_disposed) return;
      _counts = counts;
      notifyListeners();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Gives the menu's [WaitingCounts] to the pages under it, so a page that approves or closes something can
/// update the numbers in the menu at once.
class WaitingCountsScope extends InheritedNotifier<WaitingCounts> {
  const WaitingCountsScope({super.key, required WaitingCounts counts, required super.child}) : super(notifier: counts);

  /// The counts for the menu, which rebuilds when they change. Null outside the staff menu or for non-admins.
  static WaitingCounts? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WaitingCountsScope>()?.notifier;

  /// Reads the counts again. Does nothing outside the staff menu (tests of a single page) or for non-admins.
  static void refresh(BuildContext context) =>
      context.getInheritedWidgetOfExactType<WaitingCountsScope>()?.notifier?.refresh();
}
