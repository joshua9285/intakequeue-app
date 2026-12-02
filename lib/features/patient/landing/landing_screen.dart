import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/constants.dart';

/// Public landing page (Fig. 1). Owner: Jane Arianne A. Gaela.
/// The first thing shown is the choice between the two sites of the system: patient, or admin and staff.
class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 800;

    final patient = _ModeCard(
      title: 'Patient',
      description: 'For patients and families of RHU Luisiana.',
      icon: Icons.person,
      background: scheme.primary,
      foreground: scheme.onPrimary,
      features: const ['Book an appointment', 'Get a queue number and follow it', 'Manage family members'],
      enterLabel: 'Enter as patient',
      onEnter: () => context.go(Routes.login),
      createLabel: 'Create patient account',
      onCreate: () => context.go(Routes.register),
    );
    final staff = _ModeCard(
      title: 'Admin / Staff',
      description: 'For authorized RHU personnel only.',
      icon: Icons.admin_panel_settings,
      background: scheme.inverseSurface,
      foreground: scheme.onInverseSurface,
      features: const [
        'Manage the patient queue',
        'View the barangay health service map',
        'Manage records and settings',
      ],
      enterLabel: 'Enter as admin or staff',
      onEnter: () => context.go(Routes.staffLogin),
      createLabel: 'Create staff account',
      onCreate: () => context.go(Routes.staffRegister),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppText.appName),
        actions: [
          TextButton(onPressed: () => context.go(Routes.display), child: const Text('Queue display')),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              children: [
                Text(
                  AppText.siteName,
                  textAlign: TextAlign.center,
                  style: text.titleMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose how you will use IntakeQueue',
                  textAlign: TextAlign.center,
                  style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 24),
                if (wide)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: patient),
                        const SizedBox(width: 24),
                        Expanded(child: staff),
                      ],
                    ),
                  )
                else ...[
                  patient,
                  const SizedBox(height: 16),
                  staff,
                ],
                const SizedBox(height: 32),
                Text(
                  '${AppText.fullTitle} · Thesis prototype for pilot testing. '
                  'Your information is protected under the Data Privacy Act of 2012.',
                  style: text.bodySmall?.copyWith(color: scheme.outline),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the two ways into the system. Narrow screens hide the feature list so both choices fit.
class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.features,
    required this.enterLabel,
    required this.onEnter,
    required this.createLabel,
    required this.onCreate,
  });

  final String title, description, enterLabel, createLabel;
  final IconData icon;
  final Color background, foreground;
  final List<String> features;
  final VoidCallback onEnter, onCreate;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: background,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, size: 36, color: foreground),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: text.headlineSmall?.copyWith(color: foreground, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(description, style: text.bodyLarge),
                if (MediaQuery.sizeOf(context).width >= 800)
                  for (final f in features)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(Icons.check, size: 20, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 8),
                          Expanded(child: Text(f, style: text.bodyLarge)),
                        ],
                      ),
                    ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: background,
                    foregroundColor: foreground,
                    minimumSize: const Size(64, 48),
                  ),
                  onPressed: onEnter,
                  child: Text(enterLabel),
                ),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: onCreate, child: Text(createLabel)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
