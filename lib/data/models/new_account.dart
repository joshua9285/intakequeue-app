/// Removes spaces and dashes from a phone number.
String cleanNumber(String value) => value.replaceAll(RegExp(r'[\s-]'), '');

/// A patient who signed up without an email gets an address on this domain, made by the `patient-signup` function.
/// It never receives mail (.invalid is reserved for that) and is never shown. Keep in step with that function.
const placeholderEmailDomain = 'no-email.intakequeue.invalid';

/// True for the hidden address of an account made without an email.
bool isPlaceholderEmail(String? email) => email != null && email.toLowerCase().endsWith('@$placeholderEmailDomain');

/// What sign-up sends to Supabase Auth. Patient details are NOT here: they are saved
/// in `patients` after log in, so they never sit in the login token.
/// A patient may leave [email] empty and log in with the mobile number or username instead.
class NewAccount {
  const NewAccount.patient({this.email = '', required this.password, this.username = '', this.mobileNumber = ''})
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

  /// A patient account made without an email (through the `patient-signup` function).
  bool get withoutEmail => !isStaff && email.trim().isEmpty;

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
