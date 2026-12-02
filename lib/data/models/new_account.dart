/// Removes spaces and dashes from a phone number.
String cleanNumber(String value) => value.replaceAll(RegExp(r'[\s-]'), '');

/// What sign-up sends to Supabase Auth. Patient details are NOT here: they are saved
/// in `patients` after log in, so they never sit in the login token.
class NewAccount {
  const NewAccount.patient({required this.email, required this.password, this.username = '', this.mobileNumber = ''})
    : isStaff = false,
      fullName = '',
      position = '';

  const NewAccount.staff({
    required this.email,
    required this.password,
    required this.username,
    required this.fullName,
    required this.position,
    this.mobileNumber = '',
  }) : isStaff = true;

  final bool isStaff;
  final String email, password, username, mobileNumber, fullName, position;

  /// Read by the `handle_new_user` trigger. It can only make a patient or PENDING staff, never a role.
  Map<String, dynamic> get metadata => {
    'account_type': isStaff ? 'staff' : 'patient',
    if (username.trim().isNotEmpty) 'username': username.trim(),
    if (mobileNumber.trim().isNotEmpty) 'mobile_number': cleanNumber(mobileNumber),
    if (isStaff) 'full_name': fullName.trim(),
    if (isStaff) 'requested_position': position.trim(),
  };
}

/// The mobile number as stored for logins: +639XXXXXXXXX (`user_profiles.mobile_number`).
String toLoginMobile(String value) {
  final v = cleanNumber(value);
  return v.startsWith('09') ? '+63${v.substring(1)}' : v;
}
