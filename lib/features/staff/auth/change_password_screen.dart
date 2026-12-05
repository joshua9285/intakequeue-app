import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/role_guard.dart';
import '../../../app/session.dart';
import '../../../core/utils/password_rules.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart';
import '../../../core/widgets/confirm_log_out.dart';
import '../../../data/repositories/own_password_source.dart';
import '../../../core/widgets/paragraph.dart';
import '../../../data/repositories/password_reset_source.dart' show PasswordResetException;

/// Set your password (Fig. 7). Owner: Mark Joshua B. Cajayon.
///
/// Staff whose account was made with a temporary password (`must_change_password`) are sent here by the
/// role guard and cannot open anything else until they choose their own. Same rules and look as the
/// reset-password page. After saving they stay logged in on this computer, other devices are logged out,
/// a database trigger clears the flag, and they go to their home page.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.source});

  final OwnPasswordSource source;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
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

  String? get _mismatch => (_tried || _confirm.text.isNotEmpty) && _confirm.text != _password.text
      ? 'The two passwords are not the same'
      : null;

  Future<void> _save() async {
    setState(() => _tried = true);
    final password = _password.text;
    if (!PasswordRules.isStrong(password, email: widget.source.email) || password != _confirm.text) return;
    final session = SessionScope.of(context);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.source.setOwnPassword(password);
      // The trigger cleared must_change_password; reload so the role guard lets them in.
      await session.refresh();
    } on PasswordResetException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
      return;
    } catch (_) {
      // The password is saved but the profile did not reload: logging in again shows the right page.
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Your password is saved, but the page could not continue. Log out and log in again.';
        });
      }
      return;
    }
    messenger.showSnackBar(const SnackBar(content: Text('Password saved. Use it from now on.')));
    router.go(homeFor(session.snapshot));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final password = _password.text;
    final checks = PasswordRules.check(password, email: widget.source.email);
    final tooLong = password.length > PasswordRules.maxLength;
    final name = SessionScope.of(context).snapshot.staff?.fullName;
    return AuthPage(
      side: AuthSide.staff,
      title: 'Set your password',
      subtitle:
          '${name == null || name.isEmpty ? 'Your' : '$name, your'} account has a temporary password. '
          'Choose your own before you start.',
      showOther: false,
      children: [
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('new-password'),
                controller: _password,
                enabled: !_saving,
                obscureText: !_show,
                autofocus: true,
                autofillHints: const [AutofillHints.newPassword],
                maxLength: PasswordRules.maxLength + 1,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'New password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  counterText: '',
                  errorText: tooLong ? 'Use at most ${PasswordRules.maxLength} characters' : null,
                  suffixIcon: IconButton(
                    tooltip: _show ? 'Hide password' : 'Show password',
                    icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('confirm-password'),
                controller: _confirm,
                enabled: !_saving,
                obscureText: !_show,
                autofillHints: const [AutofillHints.newPassword],
                maxLength: PasswordRules.maxLength + 1,
                decoration: InputDecoration(
                  labelText: 'Type it again',
                  prefixIcon: const Icon(Icons.lock_outline),
                  counterText: '',
                  errorText: _mismatch,
                ),
                onSubmitted: (_) => _save(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Semantics(
          label: 'Password requirements',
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
                        color: c.met ? scheme.primary : (_tried ? scheme.error : scheme.onSurfaceVariant),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Paragraph('${c.label}${c.met ? ' (done)' : ''}', style: text.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 16)],
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save and continue'),
        ),
        const SizedBox(height: 8),
        Paragraph(
          'You stay logged in here. Any other device logged in with the temporary password is logged out.',
          style: text.bodySmall,
        ),
        const Divider(height: 28),
        TextButton(onPressed: _saving ? null : () => confirmLogOut(context), child: const Text('Log out')),
      ],
    );
  }
}
