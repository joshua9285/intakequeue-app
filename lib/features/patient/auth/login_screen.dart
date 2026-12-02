import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/login_form.dart';

/// Patient log in (Fig. 2). Owner: Jane Arianne A. Gaela.
/// Working: signs in with Supabase Auth; the role guard then opens the patient home.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AuthCard(
      title: 'Patient log in',
      subtitle: 'Book appointments and follow your queue number at RHU Luisiana.',
      children: [
        const LoginForm(submitLabel: 'Log in'),
        const SizedBox(height: 8),
        TextButton(onPressed: () => context.go(Routes.forgotPassword), child: const Text('Forgot password?')),
        const Divider(height: 28),
        OutlinedButton(onPressed: () => context.go(Routes.register), child: const Text('Create an account')),
        const SizedBox(height: 8),
        TextButton(onPressed: () => context.go(Routes.landing), child: const Text('Back to home')),
      ],
    );
  }
}
