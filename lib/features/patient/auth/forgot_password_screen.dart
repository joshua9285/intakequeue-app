import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/placeholder_page.dart';

/// Reset your password (Fig. 2). Owner: Jane Arianne A. Gaela.
/// PLACEHOLDER: replace the PlaceholderPage with the real screen; keep the checklist until it is done.
class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    const ScreenSpec(
      title: 'Reset your password',
      figures: 'Fig. 2',
      owner: Owner.jane,
      purpose: 'The patient asks for a password-reset link by email.',
      checklist: [
        'Email field with validation',
        'Send reset link (Supabase resetPasswordForEmail); always show the same message so emails cannot be guessed',
        'Page where the link lands to set the new password',
        'Link back to log in',
      ],
      database: ['auth.resetPasswordForEmail', 'auth.updateUser (new password)'],
      links: [PageLink('Back to log in', Routes.login)],
    ),
  );
}
