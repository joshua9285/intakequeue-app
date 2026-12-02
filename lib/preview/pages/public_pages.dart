import 'package:material_ui/material_ui.dart';

import '../sample_data.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/patient_fields.dart';
import '../widgets/shells.dart';
import '../widgets/ui.dart';

class LandingPage extends StatelessWidget {
  const LandingPage({super.key});
  @override
  Widget build(BuildContext context) => PublicPage(
    title: 'Know your place in line before you leave home',
    subtitle: 'Rural Health Unit of Luisiana, Laguna',
    children: [
      Section('Who is using IntakeQueue?', [
        ButtonRow([
          FilledButton(onPressed: () => go(context, '/patient/login'), child: const Text('I am a patient')),
          OutlinedButton(onPressed: () => go(context, '/staff/login'), child: const Text('I am RHU staff')),
          OutlinedButton(onPressed: () => go(context, '/display'), child: const Text('Public queue display')),
        ]),
        const Gap(8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => go(context, '/patient/register'),
            child: const Text('Register as a new patient'),
          ),
        ),
      ]),
      FormGrid(const [
        Section('Book a time', [Text('Booking gives you a queue number and an estimated turn.')]),
        Section('Register once', [Text('Your basic information is saved and used on every visit.')]),
        Section('Watch the queue', [
          Text('See your number and who is being served. Senior citizens, PWD and pregnant women are given priority once staff confirm it.'),
        ]),
      ], columns: 3),
      Section('Now serving', [
        const BoardTable(),
        const Text('Queue numbers only. Patient names are never shown. Sample data.'),
      ]),
      Section(
        'Services and schedules',
        [
          SimpleTable(const ['Service', 'Schedule'], [for (final s in services.take(5)) [s.name, s.schedule]]),
        ],
        action: TextButton(onPressed: () => go(context, '/services'), child: const Text('See all')),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(onPressed: () => go(context, '/privacy'), child: const Text('Data Privacy Notice')),
      ),
    ],
  );
}

class BoardTable extends StatelessWidget {
  const BoardTable({super.key});
  @override
  Widget build(BuildContext context) =>
      const SimpleTable(['Station', 'Now serving', 'Next', 'Note'], board);
}

class ServicesPage extends StatelessWidget {
  const ServicesPage({super.key});
  @override
  Widget build(BuildContext context) => PublicPage(
    title: 'Services and schedules',
    children: [
      Section('All services', [
        SimpleTable(const ['Service', 'Schedule'], [for (final s in services) [s.name, s.schedule]]),
        const Text('To be confirmed with the RHU.'),
      ]),
    ],
  );
}

class PrivacyNoticePage extends StatelessWidget {
  const PrivacyNoticePage({super.key});
  @override
  Widget build(BuildContext context) => const PublicPage(
    title: 'Data Privacy Notice',
    children: [
      Section('RA 10173, Data Privacy Act of 2012', [Text(consentText)]),
    ],
  );
}

/// Waiting-area screen (Fig. 15). Numbers only.
class DisplayPage extends StatelessWidget {
  const DisplayPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.dark,
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              children: [
                Text('RHU Luisiana: Now serving', style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white)),
                const Text('Live · Last update 9:42 AM (sample)', style: TextStyle(color: Colors.white)),
              ],
            ),
            const Gap(),
            // Shown only while a disruption is open or the connection drops.
            const Notice('Notices appear here: disruption, station paused, or Reconnecting with the last update time.'),
            FormGrid([
              for (final b in board)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(b[0], style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                        const Gap(),
                        Text(b[1], style: Theme.of(context).textTheme.displayMedium),
                        const Gap(),
                        Text('Next: ${b[2]}'),
                        if (b[3].isNotEmpty) StatusTag(b[3]),
                      ],
                    ),
                  ),
                ),
            ], columns: 4, minWidth: 220),
            const Gap(),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                const Text('Queue numbers only. Names are never shown. Sample data.', style: TextStyle(color: Colors.white)),
                TextButton(
                  onPressed: () => Navigator.of(context).canPop()
                      ? Navigator.pop(context)
                      : go(context, '/', replace: true),
                  child: const Text('Exit display', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class LoginChoicePage extends StatelessWidget {
  const LoginChoicePage({super.key});
  @override
  Widget build(BuildContext context) => PublicPage(
    title: 'Log in as',
    maxWidth: 480,
    children: [
      FilledButton(onPressed: () => go(context, '/patient/login'), child: const Text('I am a patient')),
      const Gap(),
      OutlinedButton(onPressed: () => go(context, '/staff/login'), child: const Text('I am RHU staff')),
    ],
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.staff});
  final bool staff;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final site = widget.staff ? '/staff' : '/patient';
    return PublicPage(
      title: widget.staff ? 'Staff log in' : 'Patient log in',
      subtitle: widget.staff ? 'For authorized RHU personnel only.' : 'See your appointments and queue status.',
      maxWidth: 480,
      children: [
        const Notice('UI preview: login is not connected yet. Type anything to continue; do not enter a real password.'),
        Form(
          key: _form,
          child: Section('Log in', [
            AppField('Email, mobile number or username', required: true),
            const Gap(),
            AppField('Password', required: true, obscure: true),
            if (widget.staff) ...[
              const Gap(),
              Choice(
                'Preview as (removed once login is connected)',
                [for (final r in StaffRole.values) r.label],
                value: previewRole.value.label,
                onChanged: (v) {
                  if (v != null) previewRole.value = StaffRole.values.firstWhere((r) => r.label == v);
                },
              ),
            ],
            const Gap(),
            FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) {
                  Navigator.of(context).pushNamedAndRemoveUntil(site, (_) => false);
                }
              },
              child: const Text('Log in'),
            ),
            TextButton(onPressed: () => go(context, '$site/forgot'), child: const Text('Forgot password?')),
            TextButton(
              onPressed: () => go(context, '$site/register'),
              child: const Text('No account yet? Create account'),
            ),
          ]),
        ),
      ],
    );
  }
}

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, required this.staff});
  final bool staff;
  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _form = GlobalKey<FormState>();
  @override
  Widget build(BuildContext context) => PublicPage(
    title: 'Forgot password',
    maxWidth: 480,
    children: [
      if (widget.staff) const Notice('You can also ask the RHU administrator to reset your password.'),
      Form(
        key: _form,
        child: Section('Send a reset link', [
          AppField('Email', required: true, validator: validEmail),
          const Gap(),
          FilledButton(
            onPressed: () {
              if (_form.currentState!.validate()) notConnected(context, 'Reset link');
            },
            child: const Text('Send reset link'),
          ),
        ]),
      ),
    ],
  );
}

/// Opened from the emailed link, or when `must_change_password` is set.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key, this.forced = false});
  final bool forced;
  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PublicPage(
    title: widget.forced ? 'Change your password' : 'Set a new password',
    maxWidth: 480,
    children: [
      if (widget.forced) const Notice('An administrator set your password. Choose your own before continuing.'),
      Form(
        key: _form,
        child: Section('New password', [
          ...passwordFields(_password),
          FilledButton(
            onPressed: () {
              if (_form.currentState!.validate()) notConnected(context, 'New password');
            },
            child: const Text('Save password'),
          ),
        ]),
      ),
    ],
  );
}

List<Widget> passwordFields(TextEditingController password) => [
  AppField('Password', required: true, obscure: true, controller: password, helper: 'At least 8 characters', validator: validPassword),
  const Gap(),
  AppField(
    'Confirm password',
    required: true,
    obscure: true,
    validator: (v) => v == password.text.trim() ? null : 'Passwords do not match',
  ),
  const Gap(),
];

/// Fig. 2: consent first, then basic information, then the result.
class PatientRegisterPage extends StatefulWidget {
  const PatientRegisterPage({super.key});
  @override
  State<PatientRegisterPage> createState() => _PatientRegisterPageState();
}

class _PatientRegisterPageState extends State<PatientRegisterPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  int _step = 0;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PublicPage(
    title: 'Patient registration',
    subtitle: 'Step ${_step + 1} of 3: ${const ['Privacy notice', 'Your details', 'Done'][_step]}',
    children: switch (_step) {
      0 => [
        ConsentBox(
          onAgree: () => setState(() => _step = 1),
          onDecline: () async {
            await inform(
              context,
              'Registration stopped',
              'No data was saved. You can still be served as a walk-in at the RHU.',
            );
            if (context.mounted) go(context, '/', replace: true);
          },
        ),
      ],
      1 => [
        const Notice('Only basic information is asked here. RHU health workers enter the clinical details.'),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const PatientFields(),
              Section('Your login', [
                FormGrid([
                  AppField('Email', required: true, validator: validEmail),
                  AppField('Login mobile number (optional)', hint: '09XX XXX XXXX', helper: 'One login per number', validator: validMobile),
                  AppField('Username (optional)', validator: validUsername),
                ], columns: 3),
                const Gap(),
                ...passwordFields(_password),
              ]),
              Section('Optional consents', [
                const CheckItem('The RHU may message me about my schedule. (No SMS is sent by this system; only the consent is recorded.)'),
                const CheckItem('The RHU may take my photo for the PhilHealth Konsulta package.'),
              ]),
              ButtonRow([
                FilledButton(
                  onPressed: () {
                    if (_form.currentState!.validate()) {
                      setState(() => _step = 2);
                    } else {
                      toast(context, 'Please correct the highlighted fields.');
                    }
                  },
                  child: const Text('Create account'),
                ),
                TextButton(onPressed: () => setState(() => _step = 0), child: const Text('Back')),
              ]),
            ],
          ),
        ),
      ],
      _ => [
        const Notice('Preview only: no account was created.'),
        Section('Account created', [
          const InfoRow('Patient number', 'P-000001 (sample)'),
          const Text('If the name and birthdate match another record, the RHU reviews it. Records are never merged automatically.'),
          const Gap(),
          FilledButton(onPressed: () => go(context, '/patient/login', replace: true), child: const Text('Go to log in')),
        ]),
      ],
    },
  );
}

/// Staff sign-up, checked by an administrator before the first log in.
class StaffRegisterPage extends StatefulWidget {
  const StaffRegisterPage({super.key});
  @override
  State<StaffRegisterPage> createState() => _StaffRegisterPageState();
}

class _StaffRegisterPageState extends State<StaffRegisterPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PublicPage(
    title: 'Create staff account',
    subtitle: 'For authorized RHU personnel only.',
    maxWidth: 480,
    children: [
      const Notice('An administrator checks new accounts and sets the role. You have no access until then.'),
      Form(
        key: _form,
        child: Section('Your details', [
          AppField('Full name', required: true),
          const Gap(),
          AppField('Position', required: true, helper: 'For checking only. It does not set your access.'),
          const Gap(),
          AppField('Username', required: true, validator: validUsername),
          const Gap(),
          AppField('Email', required: true, validator: validEmail),
          const Gap(),
          AppField('Mobile number (optional)', validator: validMobile),
          const Gap(),
          ...passwordFields(_password),
          FilledButton(
            onPressed: () {
              if (_form.currentState!.validate()) go(context, '/staff/pending', replace: true);
            },
            child: const Text('Create account'),
          ),
        ]),
      ),
    ],
  );
}

class StaffStatusPage extends StatelessWidget {
  const StaffStatusPage({super.key, required this.title, required this.message});
  final String title, message;
  @override
  Widget build(BuildContext context) => PublicPage(
    title: title,
    maxWidth: 480,
    children: [
      Notice(message),
      FilledButton(onPressed: () => go(context, '/staff/login', replace: true), child: const Text('Back to log in')),
    ],
  );
}

class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});
  @override
  Widget build(BuildContext context) => PublicPage(
    title: 'Page not found',
    children: [
      FilledButton(onPressed: () => go(context, '/', replace: true), child: const Text('Back to home')),
    ],
  );
}
