import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../i18n/language.dart';
import '../../app/session.dart';
import '../utils/validators.dart';
import 'app_notice.dart';
import 'resend_confirmation.dart';

/// Log in form (email, mobile number or username) used by the patient login (Fig. 2) and the staff login (Fig. 7).
/// After a successful sign-in the role guard sends the user to the right home page.
class LoginForm extends StatefulWidget {
  const LoginForm({super.key, required this.submitLabel});

  final String submitLabel;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  /// What was typed when log in was refused because the email is not confirmed yet.
  String? _notConfirmed;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = _notConfirmed = null;
    });
    try {
      await SessionScope.of(context).signIn(identifier: _email.text, password: _password.text);
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          _error = authMessage(e);
          if (e.code == 'email_not_confirmed') _notConfirmed = _email.text.trim();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not log in. Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('login-email'),
              controller: _email,
              decoration: InputDecoration(
                labelText: context.tr('Email, mobile number or username'),
                prefixIcon: Icon(Icons.person_outline),
              ),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              validator: (v) => Validators.required(v, label: context.tr('Email, mobile number or username')),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('login-password'),
              controller: _password,
              decoration: InputDecoration(
                labelText: context.tr('Password'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: context.tr(_showPassword ? 'Hide password' : 'Show password'),
                  icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _showPassword = !_showPassword),
                ),
              ),
              obscureText: !_showPassword,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => Validators.required(v, label: context.tr('Password')),
            ),
            if (_error != null) ...[const SizedBox(height: 12), AppNotice(_error!)],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(context.tr(widget.submitLabel)),
            ),
            // A Form inside this one keeps its own check, so an empty email here never blocks logging in.
            if (_notConfirmed != null) ...[
              const SizedBox(height: 20),
              ResendConfirmation(
                key: ValueKey(_notConfirmed),
                email: _notConfirmed!.contains('@') ? _notConfirmed : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Supabase Auth errors in plain words.
String authMessage(AuthException e) => switch (e.code) {
  'invalid_credentials' || 'bad_request' => 'Wrong login or password.',
  'email_not_confirmed' => 'Confirm your email first. Open the link we sent you, then log in.',
  'too_many_attempts' || 'over_request_rate_limit' => 'Too many tries. Wait a few minutes and try again.',
  'over_email_send_rate_limit' => 'Too many confirmation emails were sent. Try again in an hour.',
  'email_address_not_authorized' ||
  'email_address_invalid' => 'An email cannot be sent to this address. Use another email.',
  'user_already_exists' || 'email_exists' => 'This email already has an account. Log in instead.',
  'weak_password' => 'Choose a stronger password.',
  'unavailable' => 'Mobile number and username log in is not available right now. Use your email.',
  'identifier_taken' => 'This mobile number or username already has an account. Log in instead.',
  'identifier_required' => 'Give a mobile number or a username to log in with.',
  'signup_unavailable' =>
    'Signing up without an email is not available right now. Add an email, or register at the RHU front desk.',
  _ =>
    e.message.contains('Database error') ? 'Not saved. The username or mobile number may already be used.' : e.message,
};
