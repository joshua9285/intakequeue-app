/// Staff roles, matching the `public.staff_role` enum in the database.
enum StaffRole {
  admin('admin', 'Admin'),
  desk('front_desk', 'Front desk'),
  healthWorker('health_staff', 'Health staff');

  const StaffRole(this.dbValue, this.label);

  /// Value stored in the database.
  final String dbValue;

  /// Text shown on screen.
  final String label;

  static StaffRole fromDb(String value) => StaffRole.values.firstWhere(
    (r) => r.dbValue == value,
    orElse: () => throw ArgumentError('Unknown staff role: $value'),
  );
}
