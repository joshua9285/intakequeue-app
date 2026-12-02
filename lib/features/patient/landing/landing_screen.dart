import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/constants.dart';

/// Public landing page (Fig. 1, 2). Owner: Jane Arianne A. Gaela.
/// The front door for patients; staff and the waiting-area TV have their own entry links.
class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppText.siteName,
          style: text.titleMedium?.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(
          'Book your visit and follow your queue number from your phone.',
          style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, height: 1.1),
        ),
        const SizedBox(height: 14),
        Text(
          'Choose a service and time online, present your reference number at the front desk, '
          'then watch your number move from Vital Signs to Pharmacy. No names are called out loud.',
          style: text.titleMedium?.copyWith(height: 1.45),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: () => context.go(Routes.register),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Create an account'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go(Routes.login),
              icon: const Icon(Icons.login),
              label: const Text('Log in'),
            ),
          ],
        ),
      ],
    );

    final steps = Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your visit, step by step', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            for (final (i, s) in const [
              'Book a service and time slot',
              'Check in at the front desk with your reference number',
              'Vital Signs',
              'PhilHealth check, health assessment and photo consent',
              'Consultation',
              'Pharmacy',
            ].indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 13))),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s, style: text.bodyLarge)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppText.appName),
        actions: [
          TextButton(onPressed: () => context.go(Routes.display), child: const Text('Queue display')),
          TextButton(onPressed: () => context.go(Routes.staffLogin), child: const Text('Staff')),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              children: [
                wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(flex: 6, child: intro),
                          const SizedBox(width: 40),
                          Expanded(flex: 4, child: steps),
                        ],
                      )
                    : Column(children: [intro, const SizedBox(height: 28), steps]),
                const SizedBox(height: 40),
                Text(
                  '${AppText.fullTitle} · Thesis prototype for pilot testing. '
                  'Your information is protected under the Data Privacy Act of 2012.',
                  style: text.bodySmall?.copyWith(color: theme.colorScheme.outline),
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
