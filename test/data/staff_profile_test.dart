import 'package:flutter_test/flutter_test.dart';
import 'package:intakequeue_app/data/models/staff_profile.dart';
import 'package:intakequeue_app/data/models/staff_role.dart';

void main() {
  Map<String, dynamic> user({bool active = true}) => {
    'user_id': 'u1',
    'account_type': 'staff',
    'username': 'desk.test',
    'is_active': active,
  };
  Map<String, dynamic> staff({String status = 'approved', String? role = 'front_desk'}) => {
    'user_id': 'u1',
    'full_name': 'Test Desk',
    'role': role,
    'approval_status': status,
    'can_enter_diagnosis': false,
    'must_change_password': true,
  };

  test('reads the database role names', () {
    expect(StaffRole.fromDb('front_desk'), StaffRole.desk);
    expect(StaffRole.fromDb('health_staff'), StaffRole.healthWorker);
    expect(StaffRole.fromDb('admin'), StaffRole.admin);
  });

  test('builds a profile from user_profiles, staff_profiles and station assignments', () {
    final p = StaffProfile.fromRows(user: user(), staff: staff(), stationIds: ['VITALS']);
    expect(p.role, StaffRole.desk);
    expect(p.username, 'desk.test');
    expect(p.stationIds, ['VITALS']);
    expect(p.mustChangePassword, isTrue);
    expect(p.canWork, isTrue);
  });

  test('only approved, active staff with a role may work (same rule as private.staff_role)', () {
    expect(
      StaffProfile.fromRows(
        user: user(),
        staff: staff(status: 'pending', role: null),
      ).canWork,
      isFalse,
    );
    expect(
      StaffProfile.fromRows(
        user: user(),
        staff: staff(status: 'rejected'),
      ).canWork,
      isFalse,
    );
    expect(StaffProfile.fromRows(user: user(active: false), staff: staff()).canWork, isFalse);
  });
}
