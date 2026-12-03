import 'package:material_ui/material_ui.dart';

/// The body of a Queue page that has two steps: the first on the left, the next one on the right.
///
/// On a wide screen (960 or more) the two sit side by side, so the page uses the whole width.
/// On a narrow screen they stack, [main] first, in one column of at most 820 (as before).
class StaffColumns extends StatelessWidget {
  const StaffColumns({super.key, required this.main, this.side = const [], this.waiting});

  /// The first step, on the left.
  final List<Widget> main;

  /// The next step or its result, on the right. Empty until the first step is done.
  final List<Widget> side;

  /// Shown on the right while [side] is empty, on a wide screen only, saying what comes there.
  /// Without it, [main] takes the whole width (for a page with nothing beside it).
  final StaffWaiting? waiting;

  /// From this width the columns sit side by side.
  static const wideFrom = 960.0;

  /// Past this, the columns stop growing, so fields stay a readable length.
  static const maxWidth = 1600.0;

  /// The narrow single column.
  static const narrowMax = 820.0;

  static const gap = 24.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      if (size.maxWidth < wideFrom) {
        // A little more space between the two steps than inside one.
        return _capped(narrowMax, _column([...main, if (side.isNotEmpty) const SizedBox(height: 12), ...side]));
      }
      final right = side.isNotEmpty ? side : [?waiting];
      if (right.isEmpty) return _capped(maxWidth, _column(main));
      return _capped(
        maxWidth,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _column(main)),
            const SizedBox(width: gap),
            Expanded(child: _column(right)),
          ],
        ),
      );
    },
  );

  static Widget _column(List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);

  static Widget _capped(double width, Widget child) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

/// The right column before its step starts: what will come there and what to do first.
/// An outline only, lighter than a card, so it reads as a place, not as content.
class StaffWaiting extends StatelessWidget {
  const StaffWaiting({super.key, required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, color: scheme.onSurfaceVariant)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleLarge?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 6),
                Text(message, style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
