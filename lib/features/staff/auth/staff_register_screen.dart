import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/auth_page.dart';
import '../../../core/widgets/create_account_form.dart';
import '../../../core/widgets/resend_confirmation.dart';

/// Staff sign-up (Fig. 7). The account stays pending, with no access, until an admin approves it.
class StaffRegisterScreen extends StatefulWidget {
  const StaffRegisterScreen({super.key});

  @override
  State<StaffRegisterScreen> createState() => _StaffRegisterScreenState();
}

class _StaffRegisterScreenState extends State<StaffRegisterScreen> {
  /// The email waiting to be confirmed; null until the account is made.
  String? _email;
  bool get _confirmEmail => _email != null;

  @override
  Widget build(BuildContext context) => AuthPage(
    side: AuthSide.staff,
    step: _confirmEmail ? 1 : 0,
    formWidth: 720,
    title: _confirmEmail ? 'Check your email' : 'Create staff account',
    subtitle: _confirmEmail
        ? 'We sent a link to $_email. Open it in this browser to confirm your email. An admin must also approve the account before you can work.'
        : 'For authorized RHU personnel only. An admin must approve the account and set your role.',
    children: [
      if (!_confirmEmail)
        CreateAccountForm(isStaff: true, onConfirmEmail: (email) => setState(() => _email = email))
      else
        ResendConfirmation(email: _email),
      const SizedBox(height: 8),
      TextButton(onPressed: () => context.go(Routes.staffLogin), child: const Text('Back to log in')),
    ],
  );
}
