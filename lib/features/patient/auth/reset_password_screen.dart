import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/session.dart';
import '../../../core/utils/password_rules.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart';
import '../../../data/repositories/password_reset_source.dart';
import '../../../core/widgets/paragraph.dart';

/// Where the link in the reset email lands: choose a new password. Owner: Jane Arianne A. Gaela.
///
/// Safeguards:
/// - Only opens while a reset link is in use; the role guard keeps everything else closed until this is done
///   or cancelled, even after a reload.
/// - A live checklist of the password rules; the server checks again.
/// - After the change every login of the account is ended (all devices) and the person logs in again.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, required this.source});

  final PasswordResetSource source;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  bool _saving = false;
  bool _tried = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
    _confirm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? get _mismatch =>
      _confirm.text.isNotEmpty && _confirm.text != _password.text ? translate('The two passwords are not the same') : null;

  Future<void> _save() async {
    setState(() => _tried = true);
    final password = _password.text;
    if (!PasswordRules.isStrong(password) || password != _confirm.text) return;
    final session = SessionScope.of(context);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.source.setNewPassword(password);
    } on PasswordResetException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
      return;
    }
    await session.signOut(); // clears this browser too
    final done = translate('Password changed. Log in with your new password.');
    messenger.showSnackBar(SnackBar(content: Text(done)));
    router.go(Routes.login);
  }

  Future<void> _cancel() async {
    final session = SessionScope.of(context);
    await session.signOut();
    if (mounted) context.go(Routes.login);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final password = _password.text;
    final checks = PasswordRules.check(password);
    final tooLong = password.length > PasswordRules.maxLength;
    return AuthPage(
      side: AuthSide.patient,
      title: context.tr('Choose a new password'),
      subtitle: context.tr('Your email is confirmed. Pick a password you do not use anywhere else.'),
      showOther: false,
      children: [
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _password,
                enabled: !_saving,
                obscureText: !_show,
                autofillHints: const [AutofillHints.newPassword],
                maxLength: PasswordRules.maxLength + 1,
                decoration: InputDecoration(
                  labelText: context.tr('New password'),
                  counterText: '',
                  errorText: tooLong ? context.tr('Use at most ${PasswordRules.maxLength} characters') : null,
                  suffixIcon: IconButton(
                    tooltip: context.tr(_show ? 'Hide password' : 'Show password'),
                    icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirm,
                enabled: !_saving,
                obscureText: !_show,
                autofillHints: const [AutofillHints.newPassword],
                maxLength: PasswordRules.maxLength + 1,
                decoration: InputDecoration(labelText: context.tr('Type it again'), counterText: '', errorText: _mismatch),
                onSubmitted: (_) => _save(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          label: context.tr('Password requirements'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in checks)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        c.met ? Icons.check_circle : Icons.radio_button_unchecked,
                        size: 18,
                        color: c.met
                            ? scheme.primary
                            : (_tried && password.isNotEmpty ? scheme.error : scheme.onSurfaceVariant),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Paragraph(context.tr('${c.label}${c.met ? ' (done)' : ''}'), style: text.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 16)],
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(context.tr('Change password')),
        ),
        const SizedBox(height: 8),
        Paragraph(
          context.tr('You will be logged out of every device and asked to log in with the new password.'),
          style: text.bodySmall,
        ),
        const Divider(height: 28),
        TextButton(onPressed: _saving ? null : _cancel, child: Text(context.tr('Cancel and log in later'))),
      ],
    );
  }
}
