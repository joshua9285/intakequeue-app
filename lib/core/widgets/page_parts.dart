import 'package:material_ui/material_ui.dart';
import '../i18n/language.dart';

/// Parts the patient pages share, so Home, Book, Appointments, Family, Account and My queue look the same.

/// A scrolling page with a title, an optional line under it, and a readable maximum width.
class PatientPage extends StatelessWidget {
  const PatientPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.maxWidth = 1000,
    this.sample = false,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;
  final double maxWidth;

  /// True while the page shows made-up data (demos and tests). It then says so, like "Sample numbers" on My queue.
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 840;
    return SingleChildScrollView(
      padding: EdgeInsets.all(wide ? 24 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: Text(context.tr(title), style: text.headlineMedium)),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(context.tr(subtitle!), style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                ],
                if (sample) ...[
                  const SizedBox(height: 4),
                  Text(context.tr('Sample data · nothing is saved'), style: text.bodyMedium?.copyWith(color: scheme.secondary)),
                ],
                const SizedBox(height: 16),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A message above the content. [strong] is for what needs the patient to act (thick coloured border).
class PageBanner extends StatelessWidget {
  const PageBanner(this.message, {super.key, required this.icon, this.color, this.strong = false, this.action});

  final String message;
  final IconData icon;
  final Color? color;
  final bool strong;

  /// A button under the message, for example "Reschedule".
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final tone = color ?? scheme.secondary;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: strong ? tone.withValues(alpha: .16) : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: strong ? tone : scheme.outlineVariant, width: strong ? 2 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(icon, color: tone)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr(message), style: text.bodyLarge?.copyWith(fontWeight: strong ? FontWeight.w700 : null)),
                  if (action != null) ...[const SizedBox(height: 8), action!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A status chip. Surface-coloured so the status colour reads on any card in light and dark mode.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, this.color, {super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color, width: 2),
    ),
    child: Text(
      context.tr(label),
      style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 16),
    ),
  );
}

/// A titled card. [action] sits at the top right (or under the title on a narrow screen).
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.children, this.action});

  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              spacing: 12,
              children: [
                Text(context.tr(title), style: text.titleLarge),
                ?action,
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A label and its value on one line, wrapping on a narrow screen.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.bodyLarge;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(context.tr(label), style: text?.copyWith(color: scheme.onSurfaceVariant)),
          ),
          Expanded(
            child: Text(value, style: text?.copyWith(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

/// While a page reads its data.
class PageLoading extends StatelessWidget {
  const PageLoading({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 48),
    child: Center(child: CircularProgressIndicator()),
  );
}

/// When a page could not read its data: say so and offer to try again.
class PageError extends StatelessWidget {
  const PageError(this.message, {super.key, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(message), style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(context.tr('Try again'))),
        ],
      ),
    ),
  );
}
