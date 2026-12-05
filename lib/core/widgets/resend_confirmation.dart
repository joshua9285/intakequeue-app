import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../../app/session.dart';
import '../i18n/language.dart';
import '../utils/reset_throttle.dart';
import '../utils/validators.dart';
import 'app_notice.dart';
import 'paragraph.dart';

/// "Send the link again" for an account whose email is not confirmed yet: the email was lost, or its link
/// is older than an hour. Used after sign-up and when log in is refused for this reason (both sites).
///
/// The answer is the same for every address, so it never tells who has an account.
class ResendConfirmation extends StatefulWidget {
  const ResendConfirmation({super.key, this.email});

  /// The address used to sign up. Null when the person logged in with a mobile number or username:
  /// they type it here, because the app never learns the email behind a username.
  final String? email;

  @override
  State<ResendConfirmation> createState() => _ResendConfirmationState();
}

class _ResendConfirmationState extends State<ResendConfirmation> {
  final _throttle = ResetThrottle(key: 'confirmation_link_requests');
  final _formKey = GlobalKey<FormState>();
  final _typed = TextEditingController();
  bool _busy = false;
  String? _sent, _error;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    final email = (widget.email ?? _typed.text).trim();
    final session = SessionScope.of(context);
    setState(() {
      _busy = true;
      _sent = _error = null;
    });
    try {
      final wait = await _throttle.waitTime();
      if (wait != null) {
        final minutes = (wait.inSeconds / 60).ceil();
        _error = 'A link was just sent. Wait $minutes ${minutes == 1 ? 'minute' : 'minutes'} before asking again.';
      } else {
        await session.resendConfirmation(email);
        await _throttle.record();
        _sent = 'If $email is waiting to be confirmed, a new link is on its way. Use the newest email.';
      }
    } on AuthException catch (e) {
      _error = e.code == 'over_email_send_rate_limit' || e.code == 'over_request_rate_limit'
          ? 'A link was just sent. Wait a minute before asking again.'
          : 'The link could not be sent. Try again in a few minutes.';
    } catch (_) {
      _error = 'The link could not be sent. Check your internet connection and try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Paragraph(
            context.tr('No email? Look in the spam folder first. The link works for one hour.'),
            style: text.bodyMedium,
          ),
          const SizedBox(height: 10),
          if (widget.email == null) ...[
            TextFormField(
              key: const Key('resend-email'),
              controller: _typed,
              decoration: InputDecoration(labelText: context.tr('Email used to sign up')),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
            ),
            const SizedBox(height: 10),
          ],
          if (_error != null) ...[AppNotice(_error!), const SizedBox(height: 10)],
          if (_sent != null) ...[
            Semantics(
              liveRegion: true,
              child: Paragraph(context.tr(_sent!), style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            onPressed: _busy ? null : _send,
            icon: const Icon(Icons.mark_email_unread_outlined),
            label: Text(context.tr('Send the link again')),
          ),
        ],
      ),
    );
  }
}
