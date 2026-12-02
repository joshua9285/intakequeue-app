import 'package:intakequeue_app/app/session.dart';
import 'package:intakequeue_app/data/models/staff_profile.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';

/// A session without Supabase, for tests. Change [snapshot] to act as any kind of user.
class FakeSession extends SessionController {
  FakeSession([this._snapshot = const SessionSnapshot.guest()]);

  SessionSnapshot _snapshot;
  String? lastEmail;

  @override
  SessionSnapshot get snapshot => _snapshot;

  set snapshot(SessionSnapshot value) {
    _snapshot = value;
    notifyListeners();
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    lastEmail = email;
    snapshot = const SessionSnapshot.patient();
  }

  @override
  Future<void> signOut() async => snapshot = const SessionSnapshot.guest();
}

StaffProfile staffProfile(
  StaffRole role, {
  bool active = true,
  bool mustChangePassword = false,
  String approvalStatus = 'approved',
}) => StaffProfile(
  userId: 'id-${role.dbValue}',
  username: '${role.dbValue}.test',
  fullName: 'Test ${role.label}',
  role: role,
  approvalStatus: approvalStatus,
  isActive: active,
  stationIds: const ['VITALS'],
  mustChangePassword: mustChangePassword,
);

SessionSnapshot staffSession(StaffRole role, {bool mustChangePassword = false}) =>
    SessionSnapshot.staff(staffProfile(role, mustChangePassword: mustChangePassword));
