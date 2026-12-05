import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../core/utils/reset_throttle.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart';
import '../../../data/repositories/password_reset_source.dart';
import '../../../core/widgets/paragraph.dart';

/// Forgot password (patients and staff). Owner: Jane Arianne A. Gaela.
///
/// Safeguards:
/// - The answer is the same whether or not the email has an account, so nobody can use this page to find out
///   who is registered.
/// - One request at a time, a 60 second wait between requests and 5 per hour on this browser
///   (see [ResetThrottle]); Supabase Auth has its own limit, which is the real one.
/// - The link in the email is single-use and short-lived, and lands on the reset page (reset_password_screen.dart).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.source, this.throttle});

  final PasswordResetSource source;

  /// Replaced in tests.
  final ResetThrottle? throttle;

  /// Letters of the name hidden: `jane@example.com` becomes `ja**@example.com`.
  static String mask(String email) {
    final at = email.indexOf('@');
    if (at < 1) return email;
    final name = email.substring(0, at);
    final shown = name.length <= 2 ? 1 : 2;
    return '${name.substring(0, shown)}${'*' * (name.length - shown).clamp(2, 6)}${email.substring(at)}';
  }

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  late final ResetThrottle _throttle = widget.throttle ?? ResetThrottle();

  bool _sending = false;
  String? _sentTo; // masked address of the last request
  String? _error;
  int _wait = 0; // seconds until another request is allowed
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _resumeWait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    super.dispose();
  }

  /// A reload must not clear the wait.
  Future<void> _resumeWait() async {
    final left = await _throttle.waitTime();
    if (mounted && left != null) _startCountdown(left);
  }

  void _startCountdown(Duration left) {
    _timer?.cancel();
    setState(() => _wait = left.inSeconds + (left.inMilliseconds % 1000 == 0 ? 0 : 1));
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _wait = _wait - 1);
      if (_wait <= 0) t.cancel();
    });
  }

  static String? _check(String? value) {
    final v = (value ?? '').trim();
    if (v.length > 254) return 'That email is too long';
    return Validators.email(v);
  }

  Future<void> _submit() async {
    if (_sending || _wait > 0) return;
    if (!_form.currentState!.validate()) return;
    final email = _email.text.trim();

    final left = await _throttle.waitTime();
    if (!mounted) return;
    if (left != null) {
      _startCountdown(left);
      setState(() => _error = 'Please wait before asking again. A link is already on its way if the account exists.');
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await widget.source.sendLink(email);
    if (result != ResetLinkResult.offline) await _throttle.record();
    if (!mounted) return;
    switch (result) {
      case ResetLinkResult.sent:
        setState(() {
          _sending = false;
          _sentTo = ForgotPasswordScreen.mask(email);
        });
        _startCountdown(ResetThrottle.cooldown);
      case ResetLinkResult.rateLimited:
        setState(() {
          _sending = false;
          _error = 'Too many requests right now. Wait a few minutes, then try again.';
        });
        _startCountdown(ResetThrottle.cooldown);
      case ResetLinkResult.offline:
        setState(() {
          _sending = false;
          _error = 'Could not reach the server. Check your connection and try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sentTo = _sentTo;
    final expired = Uri.base.queryParameters['error_code'] == 'otp_expired';
    return AuthPage(
      side: AuthSide.patient,
      title: context.tr('Forgot your password?'),
      subtitle: context.tr('Enter the email you signed up with. We will send a link to choose a new password.'),
      showOther: false,
      children: [
        if (expired) ...[
          AppNotice(context.tr('That reset link has expired or was already used. Ask for a new one below.')),
          const SizedBox(height: 16),
        ],
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _email,
                  enabled: !_sending,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.done,
                  maxLength: 254,
                  decoration: InputDecoration(
                    labelText: context.tr('Email'),
                    helperText: context.tr('Patients and staff use the same page.'),
                    counterText: '',
                  ),
                  validator: _check,
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 16)],
                FilledButton(
                  onPressed: (_sending || _wait > 0) ? null : _submit,
                  child: _sending
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(
                          context.tr(_wait > 0
                              ? 'Send again in ${_wait}s'
                              : (sentTo == null ? context.tr('Send reset link') : context.tr('Send the link again'))),
                        ),
                ),
              ],
            ),
          ),
        ),
        if (sentTo != null) ...[
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Paragraph(
                context.tr('If an account exists for $sentTo, a link to reset the password is on its way. '
                'It works once and expires soon. Check your spam folder too.'),
                style: text.bodyMedium,
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Paragraph(
          context.tr('Never share the link. RHU staff will never ask for your password.'),
          style: text.bodySmall,
        ),
        const SizedBox(height: 16),
        Text(context.tr('No email on your account?'), style: text.titleSmall),
        const SizedBox(height: 4),
        Paragraph(
          context.tr('Go to the RHU front desk with a valid ID. Staff can give you a temporary password, '
              'which you then change on the Account page.'),
          style: text.bodyMedium,
        ),
        const Divider(height: 28),
        TextButton(onPressed: () => context.go(Routes.login), child: Text(context.tr('Back to log in'))),
      ],
    );
  }
}
