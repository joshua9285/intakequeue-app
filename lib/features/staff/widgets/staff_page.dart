import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../data/repositories/connection_watch.dart';
import 'paper_columns.dart';
import '../../../core/widgets/paragraph.dart';

/// The frame of every Queue page: a tinted band at the top with the title, a status chip and a
/// short intro (same band and side space as the landing page), then the page's content.
class StaffPage extends StatelessWidget {
  const StaffPage({
    super.key,
    required this.title,
    this.intro,
    this.status,
    this.bandChildren = const [],
    required this.children,
  });

  final String title;

  /// A short sentence under the title. Optional: a page used all day can leave it out.
  final String? intro;

  /// At the right of the title, for example the Live chip.
  final Widget? status;

  /// Under the intro, inside the band: pickers, counters, main buttons.
  final List<Widget> bandChildren;
  final List<Widget> children;

  /// Side space: 24 on a wide screen, 20 on a phone, as on the landing page.
  static double gutterOf(BuildContext context) => MediaQuery.sizeOf(context).width >= 700 ? 24 : 20;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gutter = gutterOf(context);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // First thing on the page, so it is seen even on a phone.
          if (ConnectionScope.maybeOf(context)?.offline ?? false)
            Padding(padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 16), child: const OfflineBanner()),
          ColoredBox(
            // Dark mode: darker than the page, so the band still reads as a band.
            color: dark ? Palette.headerDark : Palette.line,
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Semantics(header: true, child: Text(title, style: text.headlineLarge)),
                      ?status,
                    ],
                  ),
                  if (intro != null) ...[
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Paragraph(intro!, style: text.bodyLarge),
                    ),
                  ],
                  if (bandChildren.isNotEmpty) ...[const SizedBox(height: 20), ...bandChildren],
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...children]),
          ),
        ],
      ),
    );
  }
}

/// Shown on every Queue page after 5 minutes without the server: switch to the paper log.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final amber = Theme.of(context).extension<QueueStatusColors>()!.called;
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: amber.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: amber),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.wifi_off_outlined, color: amber),
                const SizedBox(width: 10),
                Expanded(
                  child: Text("Can't reach the server", style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Paragraph(
              'For 5 minutes now. Switch to the paper log: write these 5 columns for each patient, '
              'then type them in under Outage log when the internet is back.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            const PaperColumns(),
          ],
        ),
      ),
    );
  }
}
