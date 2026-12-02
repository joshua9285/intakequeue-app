import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/login_form.dart';

/// Staff log in (Fig. 7). Owner: Mark Joshua B. Cajayon.
/// Working: signs in; the role guard sends desk staff to the front desk, health workers to
/// station selection, and admins to the admin home. New staff may ask for an
/// account; it has no access until an admin approves it and sets the role.
class StaffLoginScreen extends StatelessWidget {
  const StaffLoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthCard(
      title: 'Admin / Staff log in',
      subtitle: 'For authorized RHU Luisiana personnel only.',
      children: [
        const LoginForm(submitLabel: 'Log in'),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => context.go(Routes.staffRegister), child: const Text('Create staff account')),
        const SizedBox(height: 12),
        Text(
          'Forgot your password? Ask the RHU admin to reset it.',
          style: Theme.of(context).textTheme.bodyMedium,
          textAlign: TextAlign.justify,
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => context.go(Routes.landing), child: const Text('Back to home')),
      ],
    );
  }
}
