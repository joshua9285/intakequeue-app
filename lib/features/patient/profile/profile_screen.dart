import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/auth_page.dart' show FieldPair;
import '../../../core/widgets/confirm_log_out.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/new_account.dart' show isPlaceholderEmail;
import '../../../data/models/patient_portal.dart';
import '../../../data/repositories/patient_portal_repository.dart';
import '../../../data/repositories/patient_repository.dart';
import '../widgets/person_form.dart';

/// Account and profile (Fig. 6, roadmap J7). Owner: Jane Arianne A. Gaela.
///
/// The account holder's own basic information (same fields and checks as registration), the login
/// names (username and mobile number), the password, links to Family and Privacy, and Log out.
/// Email cannot be changed here: it is how the account is confirmed. An account made without an email shows none.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.source});

  final PatientPortalSource source;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Person? _me;
  List<Barangay>? _barangays;
  AccountInfo? _account;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final results = await Future.wait([widget.source.family(), widget.source.barangays(), widget.source.account()]);
      if (!mounted) return;
      setState(() {
        _me = (results[0] as List<Person>).where((p) => p.isHolder).firstOrNull;
        _barangays = results[1] as List<Barangay>;
        _account = results[2] as AccountInfo;
      });
    } on PortalException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) setState(() => _loadError = 'Your account could not be loaded. Check your internet connection.');
    }
  }

  void _saved(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr(message))));

  @override
  Widget build(BuildContext context) {
    final me = _me;
    final account = _account;
    return PatientPage(
      title: context.tr('Account and profile'),
      subtitle: me == null ? 'Your basic information and login settings.' : 'Patient number ${me.patientNo}',
      sample: widget.source.isSample,
      children: [
        if (_loadError != null)
          PageError(_loadError!, onRetry: _load)
        else if (_barangays == null || account == null)
          const PageLoading()
        else ...[
          if (me != null)
            _Fold(
              title: 'My basic information',
              summary: [
                me.fullName,
                if (me.birthdate != null) context.tr('born {date}', {'date': Fmt.date(me.birthdate!)}),
              ].join(' · '),
              openLabel: 'Change my information',
              children: [
                PersonForm(
                  barangays: _barangays!,
                  initial: me,
                  submitLabel: 'Save changes',
                  verifyNote: 'Changing your name or birthdate may need front-desk verification.',
                  onSubmit: (details) async {
                    await widget.source.updatePerson(me.id, details);
                    if (mounted) _saved('Your information was saved.');
                    await _load();
                  },
                ),
              ],
            )
          else
            const PageBanner('Your basic information is not saved yet.', icon: Icons.info_outline),
          _LoginSection(source: widget.source, account: account, onSaved: () => _saved('Login settings saved.')),
          _PasswordSection(source: widget.source, onSaved: () => _saved('Your password was changed.')),
          SectionCard(
            title: context.tr('More'),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => context.go(Routes.patientFamily),
                    icon: const Icon(Icons.family_restroom),
                    label: Text(context.tr('Family members')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go(Routes.patientVisits),
                    icon: const Icon(Icons.history),
                    label: Text(context.tr('Past visits')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.go(Routes.patientPrivacy),
                    icon: const Icon(Icons.privacy_tip_outlined),
                    label: Text(context.tr('Privacy requests')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => confirmLogOut(context),
                    icon: const Icon(Icons.logout),
                    label: Text(context.tr('Log out')),
                  ),
                ],
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Username and mobile number used to log in. Email is shown but not editable.
class _LoginSection extends StatefulWidget {
  const _LoginSection({required this.source, required this.account, required this.onSaved});

  final PatientPortalSource source;
  final AccountInfo account;
  final VoidCallback onSaved;

  @override
  State<_LoginSection> createState() => _LoginSectionState();
}

class _LoginSectionState extends State<_LoginSection> {
  final _formKey = GlobalKey<FormState>();
  late final _username = TextEditingController(text: widget.account.username ?? '');
  late final _mobile = TextEditingController(text: _display(widget.account.mobileNumber));

  /// Made without an email: the username or mobile number is the only way to log in, so one must stay.
  bool get _noEmail => isPlaceholderEmail(widget.account.email);
  String? _error;
  bool _busy = false;

  /// The database keeps +639XXXXXXXXX; people type 09XXXXXXXXX.
  static String _display(String? stored) =>
      (stored ?? '').startsWith('+63') ? '0${stored!.substring(3)}' : (stored ?? '');

  @override
  void dispose() {
    _username.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.source.updateLogin(username: _username.text, mobileNumber: _mobile.text);
      widget.onSaved();
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Not saved. Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Fold(
    title: 'Login settings',
    summary: context.tr('Log in with: {names}', {
      'names': [
        if (!_noEmail) widget.account.email,
        if ((widget.account.username ?? '').isNotEmpty) widget.account.username!,
        if ((widget.account.mobileNumber ?? '').isNotEmpty) _display(widget.account.mobileNumber),
      ].join(' · '),
    }),
    openLabel: 'Change login settings',
    children: [
      Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Label above the address, so a long address is never broken in the middle.
            Text(context.tr('Email'), style: Theme.of(context).textTheme.bodyMedium),
            Text(
              _noEmail ? context.tr('None. If you forget your password, ask the RHU front desk.') : widget.account.email,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: _noEmail ? null : FontWeight.w700),
            ),
            const SizedBox(height: 8),
            FieldPair(
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: TextFormField(
                  controller: _username,
                  decoration: InputDecoration(labelText: context.tr('Username (optional)')),
                  validator: Validators.username,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: TextFormField(
                  controller: _mobile,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(labelText: context.tr('Login mobile number (optional)')),
                  validator: (v) => _noEmail && (v ?? '').trim().isEmpty && _username.text.trim().isEmpty
                      ? translate('Keep a mobile number or a username. Without one you cannot log in.')
                      : Validators.mobileNumber(v),
                ),
              ),
            ),
            Text(
              context.tr(
                _noEmail
                    ? 'You can log in with your username or mobile number.'
                    : 'You can log in with your email, username or mobile number.',
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_error!)),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? context.tr('Saving...') : context.tr('Save login settings')),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Change the password: type the new one twice.
class _PasswordSection extends StatefulWidget {
  const _PasswordSection({required this.source, required this.onSaved});

  final PatientPortalSource source;
  final VoidCallback onSaved;

  @override
  State<_PasswordSection> createState() => _PasswordSectionState();
}

class _PasswordSectionState extends State<_PasswordSection> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController(), _password = TextEditingController(), _again = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.source.changePassword(currentPassword: _current.text, newPassword: _password.text);
      _current.clear();
      _password.clear();
      _again.clear();
      widget.onSaved();
    } on PortalException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Not saved. Check your internet connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Fold(
    title: 'Password',
    summary: context.tr('Change it here, also after the front desk gives you a temporary one.'),
    openLabel: 'Change password',
    children: [
      Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: TextFormField(
                controller: _current,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: context.tr('Current password')),
                validator: (v) => (v == null || v.isEmpty) ? translate('Type your current password') : null,
              ),
            ),
            FieldPair(
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: context.tr('New password'),
                    helperText: context.tr('At least 8 characters, with a letter and a number'),
                    helperMaxLines: 2,
                  ),
                  validator: Validators.password,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: TextFormField(
                  controller: _again,
                  obscureText: true,
                  decoration: InputDecoration(labelText: context.tr('Type it again')),
                  validator: (v) => v == _password.text ? null : translate('The two passwords do not match'),
                ),
              ),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: AppNotice(_error!)),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? context.tr('Saving...') : context.tr('Change password')),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// One part of the Account page, closed until the person chooses to change it: the page then shows what is saved
/// and the links below it without a long scroll through three forms.
class _Fold extends StatefulWidget {
  const _Fold({required this.title, required this.summary, required this.openLabel, required this.children});

  final String title, summary, openLabel;
  final List<Widget> children;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: widget.title,
    children: _open
        ? [
            ...widget.children,
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: () => setState(() => _open = false), child: Text(context.tr('Close'))),
            ),
          ]
        : [
            Text(widget.summary, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _open = true),
                icon: const Icon(Icons.edit_outlined),
                label: Text(context.tr(widget.openLabel)),
              ),
            ),
          ],
  );
}
