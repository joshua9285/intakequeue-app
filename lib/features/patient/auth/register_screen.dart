import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../core/constants.dart';
import '../../../core/widgets/auth_page.dart';
import '../../../core/widgets/create_account_form.dart';
import '../../../core/widgets/resend_confirmation.dart';

/// Create a patient account (Fig. 2). Owner: Jane Arianne A. Gaela.
/// Privacy notice, then the login; the basic information follows on [Routes.patientSetup].
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

enum _Step { notice, declined, form, confirmEmail }

class _RegisterScreenState extends State<RegisterScreen> {
  _Step _step = _Step.notice;
  String _email = '';

  void _go(_Step step) => setState(() => _step = step);

  @override
  Widget build(BuildContext context) => AuthPage(
    side: AuthSide.patient,
    step: _step == _Step.notice || _step == _Step.declined ? 0 : 1,
    formWidth: 720,
    title: switch (_step) {
      _Step.notice => 'Data Privacy Notice',
      _Step.declined => 'Registration stopped',
      _Step.form => 'Create a patient account',
      _Step.confirmEmail => 'Check your email',
    },
    subtitle: switch (_step) {
      _Step.notice => AppText.consentNotice,
      _Step.declined => 'Nothing was saved. You can still be served as a walk-in at the RHU.',
      _Step.form => 'Your login first. Your basic information comes next.',
      _Step.confirmEmail =>
        'We sent a link to $_email. Open it in this browser to confirm your email and continue. On another device, log in after opening it.',
    },
    children: [
      if (_step == _Step.notice) ...[
        FilledButton(onPressed: () => _go(_Step.form), child: Text(context.tr('I agree'))),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => _go(_Step.declined), child: Text(context.tr('I do not agree'))),
      ],
      if (_step == _Step.form)
        CreateAccountForm(
          isStaff: false,
          onConfirmEmail: (email) {
            _email = email;
            _go(_Step.confirmEmail);
          },
        ),
      if (_step == _Step.confirmEmail) ResendConfirmation(email: _email),
      const SizedBox(height: 8),
      TextButton(onPressed: () => context.go(Routes.login), child: Text(context.tr('Back to log in'))),
    ],
  );
}
