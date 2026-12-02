import 'package:flutter/foundation.dart';

/// Staff roles, same as the `staff_role` enum in the database.
enum StaffRole {
  frontDesk('Front desk'),
  healthStaff('Health staff'),
  admin('Administrator');

  const StaffRole(this.label);
  final String label;
}

/// UI PREVIEW ONLY. Chooses which staff menu is shown until login is connected
/// to Supabase. It grants nothing: row-level security decides real access.
final previewRole = ValueNotifier<StaffRole>(StaffRole.frontDesk);
