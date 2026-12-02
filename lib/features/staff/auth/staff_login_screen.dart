import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/login_form.dart';

/// Staff log in (Fig. 7). Owner: Mark Joshua B. Cajayon.
/// Working: signs in; the role guard sends desk staff to the front desk, health workers to
/// station selection, and admins to the admin home. There is NO sign-up here: the admin
/// creates staff accounts.
class StaffLoginScreen extends StatelessWidget {
  const StaffLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthCard(
      title: 'Staff log in',
      subtitle: 'For RHU Luisiana staff. Accounts are created by the admin.',
      children: [
        const LoginForm(submitLabel: 'Log in'),
        const SizedBox(height: 12),
        Text(
          'Forgot your password? Ask the RHU admin to reset it.',
          style: Theme.of(context).textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => context.go(Routes.landing), child: const Text('Back to home')),
      ],
    );
  }
}
