import 'staff_role.dart';

/// A staff login: `public.user_profiles` + `public.staff_profiles` + current `staff_station_assignments`.
class StaffProfile {
  const StaffProfile({
    required this.userId,
    required this.username,
    required this.fullName,
    required this.role,
    required this.approvalStatus,
    required this.isActive,
    this.stationIds = const [],
    this.canEnterDiagnosis = false,
    this.mustChangePassword = false,
  });

  final String userId;
  final String username;
  final String fullName;

  /// Empty until an admin approves the account and sets the role.
  final StaffRole? role;

  /// 'pending', 'approved' or 'rejected' (`public.staff_approval_status`).
  final String approvalStatus;

  /// From `user_profiles.is_active`; an admin can deactivate a login.
  final bool isActive;

  /// Stations this person may serve (`stations.station_id`, text codes set by the admin).
  final List<String> stationIds;

  final bool canEnterDiagnosis;
  final bool mustChangePassword;

  /// Only approved, active staff with a role may use the staff site (same rule as `private.staff_role()`).
  bool get canWork => isActive && approvalStatus == 'approved' && role != null;

  /// Builds the profile from the rows the repository reads.
  factory StaffProfile.fromRows({
    required Map<String, dynamic> user,
    required Map<String, dynamic> staff,
    List<String> stationIds = const [],
  }) {
    final role = staff['role'] as String?;
    return StaffProfile(
      userId: user['user_id'] as String,
      username: user['username'] as String? ?? '',
      fullName: staff['full_name'] as String? ?? '',
      role: role == null ? null : StaffRole.fromDb(role),
      approvalStatus: staff['approval_status'] as String? ?? 'pending',
      isActive: user['is_active'] as bool? ?? false,
      stationIds: stationIds,
      canEnterDiagnosis: staff['can_enter_diagnosis'] as bool? ?? false,
      mustChangePassword: staff['must_change_password'] as bool? ?? false,
    );
  }
}
