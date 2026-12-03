import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthApiException, AuthWeakPasswordException;

import '../../../app/routes.dart';
import '../../../app/session.dart';
import '../../../core/utils/password_rules.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/supabase_client.dart';

/// Set your password (Fig. 7). Owner: Mark Joshua B. Cajayon; built by Jane Arianne A. Gaela at Mark's request.
///
/// A staff account the admin just created or reset must choose its own password before anything else: the role
/// guard sends every page here while `must_change_password` is set. Saving changes the password in Supabase Auth,
/// a database trigger clears the flag, and the session is read again so the guard lets the person through.
/// The same rules as everywhere else ([PasswordRules]). "Log out" is always possible.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.save});

  /// Replaced in tests. Throws when the password could not be changed.
  final Future<void> Function(String newPassword)? save;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final Future<void> Function(String) _save = widget.save ?? AuthRepository(supabase).changeOwnPassword;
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
      _confirm.text.isNotEmpty && _confirm.text != _password.text ? 'The two passwords are not the same' : null;

  String _messageFor(Object e) {
    if (e is AuthWeakPasswordException) return 'That password is too easy to guess. Choose a stronger one.';
    if (e is AuthApiException && e.code == 'same_password') return 'Choose a password different from your current one.';
    return 'Could not change the password. Check your internet connection and try again.';
  }

  Future<void> _submit() async {
    setState(() => _tried = true);
    final password = _password.text;
    if (!PasswordRules.isStrong(password) || password != _confirm.text) return;
    final session = SessionScope.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _save(password);
      await session.refresh(); // the guard now sees must_change_password cleared and opens the staff home
    } catch (e) {
      if (mounted) setState(() => _error = _messageFor(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _logOut() async {
    final session = SessionScope.of(context);
    final router = GoRouter.of(context);
    await session.signOut();
    router.go(Routes.landing);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final password = _password.text;
    final checks = PasswordRules.check(password);
    final tooLong = password.length > PasswordRules.maxLength;
    return AuthPage(
      side: AuthSide.staff,
      title: 'Set your password',
      subtitle: 'Your account was created or reset by the admin. Choose your own password before you continue.',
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
                  labelText: 'New password',
                  counterText: '',
                  errorText: tooLong ? 'Use at most ${PasswordRules.maxLength} characters' : null,
                  suffixIcon: IconButton(
                    tooltip: _show ? 'Hide password' : 'Show password',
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
                decoration: InputDecoration(labelText: 'Type it again', counterText: '', errorText: _mismatch),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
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
                        color: c.met
                            ? scheme.primary
                            : (_tried && password.isNotEmpty ? scheme.error : scheme.onSurfaceVariant),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${c.label}${c.met ? ' (done)' : ''}', style: text.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 16)],
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save password and continue'),
        ),
        const Divider(height: 28),
        TextButton(onPressed: _saving ? null : _logOut, child: const Text('Log out')),
      ],
    );
  }
}
