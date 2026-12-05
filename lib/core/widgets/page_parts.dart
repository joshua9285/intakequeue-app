import 'package:material_ui/material_ui.dart';
import '../i18n/language.dart';
import 'paragraph.dart';

/// Parts the patient pages share, so Home, Book, Appointments, Family, Account and My queue look the same.

/// A scrolling page with a title, an optional line under it, and a readable maximum width.
class PatientPage extends StatelessWidget {
  const PatientPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.maxWidth = 1200,
    this.sample = false,
    this.action,
  });

  /// The main button of the page, at the right of the title (under it on a phone).
  final Widget? action;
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
      padding: wide ? const EdgeInsets.fromLTRB(32, 28, 32, 48) : const EdgeInsets.fromLTRB(16, 20, 16, 32),
      // Every page has the same width, so the left edge never jumps between pages. On a very wide screen the
      // page sits in the middle, with even space on both sides instead of one large gap on the right.
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 24,
                  runSpacing: 16,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(context.tr(title), style: wide ? text.headlineLarge : text.headlineMedium),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 4),
                            Paragraph(
                              context.tr(subtitle!),
                              style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                          // With the title, so on a phone it stays above the page's main button.
                          if (sample) ...[
                            const SizedBox(height: 4),
                            Paragraph(
                              context.tr('Sample data · nothing is saved'),
                              style: text.bodyMedium?.copyWith(color: scheme.secondary),
                            ),
                          ],
                        ],
                      ),
                    ),
                    ?action,
                  ],
                ),
                SizedBox(height: wide ? 24 : 16),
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
        child: LayoutBuilder(
          builder: (context, box) {
            final words = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Icon(icon, color: tone)),
                const SizedBox(width: 12),
                Expanded(
                  child: Paragraph(
                    context.tr(message),
                    style: text.bodyLarge?.copyWith(fontWeight: strong ? FontWeight.w700 : null),
                  ),
                ),
              ],
            );
            if (action == null) return words;
            // The button beside the words when there is room, under them on a phone.
            return box.maxWidth >= 620
                ? Row(children: [Expanded(child: words), const SizedBox(width: 16), action!])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [words, const SizedBox(height: 12), action!],
                  );
          },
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
                Semantics(header: true, child: Text(context.tr(title), style: text.titleLarge)),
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

/// A titled group without a card around it: for a list of items that are cards themselves, since a card
/// inside a card only adds lines.
class PageSection extends StatelessWidget {
  const PageSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(context.tr(title), style: Theme.of(context).textTheme.titleLarge)),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );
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

/// While a page reads its data: the shape of what is coming, so the page does not jump when it arrives.
class PageLoading extends StatelessWidget {
  const PageLoading({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr('Loading'),
    liveRegion: true,
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(minHeight: 4),
        SizedBox(height: 20),
        SkeletonBlock(height: 132),
        SizedBox(height: 16),
        SkeletonBlock(height: 88),
        SizedBox(height: 16),
        SkeletonBlock(height: 88),
      ],
    ),
  );
}

/// A plain block where content will be.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, required this.height, this.width});

  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
    ),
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
          // Read out when it appears, like AppNotice: a page that failed to load says so to a screen reader.
          Semantics(liveRegion: true, child: Paragraph(context.tr(message), style: Theme.of(context).textTheme.bodyLarge)),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(context.tr('Try again'))),
        ],
      ),
    ),
  );
}
