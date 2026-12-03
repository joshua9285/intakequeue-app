import 'package:material_ui/material_ui.dart';

/// The 5 columns of the paper log: what the desk writes for each patient while the server is out
/// of reach, and types in under Outage log afterwards. One example row shows how to fill it.
class PaperColumns extends StatelessWidget {
  const PaperColumns({super.key});

  static const columns = ['Paper no.', 'Name', 'Service', 'Time in', 'Time done'];
  static const _example = ['P-001', 'Sample Patient', 'Dental', '8:05', '8:40'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final line = BorderSide(color: scheme.outlineVariant);
    return LayoutBuilder(
      builder: (context, size) {
        // On a phone the 5 columns share the width (text wraps) instead of scrolling out of sight.
        final narrow = size.maxWidth < 520;
        Widget cell(String value, {bool head = false}) => Padding(
          padding: EdgeInsets.symmetric(horizontal: narrow ? 6 : 10, vertical: 8),
          child: Text(
            value,
            style: head
                ? text.labelLarge?.copyWith(fontWeight: FontWeight.w700)
                : text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        );
        final table = Table(
          defaultColumnWidth: narrow ? const FlexColumnWidth() : const IntrinsicColumnWidth(),
          border: TableBorder(top: line, bottom: line, horizontalInside: line, verticalInside: line),
          children: [
            TableRow(children: [for (final c in columns) cell(c, head: true)]),
            TableRow(children: [for (final c in _example) cell(c)]),
          ],
        );
        return narrow ? table : Align(alignment: Alignment.centerLeft, child: table);
      },
    );
  }
}
