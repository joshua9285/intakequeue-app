import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../i18n/language.dart';
import '../../app/session.dart';
import '../../data/models/new_account.dart';
import '../utils/validators.dart';
import 'app_notice.dart';
import 'auth_page.dart';
import 'login_form.dart';

/// Create-account form for both sites. Staff also give a name, position and a required username.
class CreateAccountForm extends StatefulWidget {
  const CreateAccountForm({super.key, required this.isStaff, required this.onConfirmEmail});

  final bool isStaff;

  /// Called with the email when the account is made but the email must be confirmed before logging in.
  final ValueChanged<String> onConfirmEmail;

  @override
  State<CreateAccountForm> createState() => _CreateAccountFormState();
}

class _CreateAccountFormState extends State<CreateAccountForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController(), _position = TextEditingController(), _username = TextEditingController();
  final _email = TextEditingController(), _mobile = TextEditingController();
  final _password = TextEditingController(), _confirm = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _position, _username, _email, _mobile, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final account = widget.isStaff
          ? NewAccount.staff(
              email: _email.text,
              password: _password.text,
              username: _username.text,
              mobileNumber: _mobile.text,
              fullName: _name.text,
              position: _position.text,
            )
          : NewAccount.patient(
              email: _email.text,
              password: _password.text,
              username: _username.text,
              mobileNumber: _mobile.text,
            );
      final loggedIn = await SessionScope.of(context).signUp(account);
      // When logged in, the role guard opens the next page by itself.
      if (!loggedIn && mounted) widget.onConfirmEmail(account.email.trim());
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = authMessage(e));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not create the account. Check your internet connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    String label,
    IconData icon,
    TextEditingController controller,
    String? Function(String?) validator, {
    bool secret = false,
    TextInputType? keyboard,
    String? helper,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: context.tr(label),
        helperText: helper,
        helperMaxLines: 4,
        prefixIcon: Icon(icon),
        suffixIcon: secret
            ? IconButton(
                tooltip: context.tr(_showPassword ? 'Hide password' : 'Show password'),
                icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              )
            : null,
      ),
      obscureText: secret && !_showPassword,
      keyboardType: keyboard,
      validator: validator,
    ),
  );

  @override
  Widget build(BuildContext context) => Form(
    key: _formKey,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isStaff) ...[
          FieldPair(
            _field('Full name', Icons.person_outline, _name, (v) => Validators.required(v, label: context.tr('Full name'))),
            _field('Position', Icons.work_outline, _position, (v) => Validators.required(v, label: context.tr('Position'))),
          ),
          _field('Email', Icons.mail_outline, _email, Validators.email, keyboard: TextInputType.emailAddress),
          FieldPair(
            _field('Username', Icons.alternate_email, _username, (v) => Validators.username(v, isRequired: true)),
            _field(
              'Mobile number (optional)',
              Icons.phone_outlined,
              _mobile,
              Validators.mobileNumber,
              keyboard: TextInputType.phone,
            ),
          ),
        ] else ...[
          // Many patients have no email: they log in with a mobile number or a username. Email is optional.
          _field(
            'Mobile number',
            Icons.phone_outlined,
            _mobile,
            (v) => _username.text.trim().isEmpty && _email.text.trim().isEmpty && (v ?? '').trim().isEmpty
                ? translate('Give a mobile number or a username to log in with.')
                : Validators.mobileNumber(v),
            keyboard: TextInputType.phone,
            helper: context.tr('You log in with it. Example: 09171234567'),
          ),
          _field(
            'Username (optional)',
            Icons.alternate_email,
            _username,
            (v) => Validators.username(v),
            helper: context.tr('If you share a phone or have no mobile number, choose a username to log in with.'),
          ),
          _field(
            'Email (optional)',
            Icons.mail_outline,
            _email,
            (v) => (v ?? '').trim().isEmpty ? null : Validators.email(v),
            keyboard: TextInputType.emailAddress,
            helper: context.tr(
              'Only needed to reset a forgotten password by yourself. Without one, the RHU front desk can help you.',
            ),
          ),
        ],
        FieldPair(
          _field(
            'Password',
            Icons.lock_outline,
            _password,
            Validators.password,
            secret: true,
            helper: context.tr('At least 8 characters, with a letter and a number'),
          ),
          _field(
            'Confirm password',
            Icons.lock_outline,
            _confirm,
            (v) => v == _password.text ? null : translate('Passwords do not match'),
            secret: true,
          ),
        ),
        if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 12)],
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? context.tr('Creating account...') : context.tr('Create account'))),
      ],
    ),
  );
}
