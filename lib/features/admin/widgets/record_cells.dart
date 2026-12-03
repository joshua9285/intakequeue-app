import 'package:material_ui/material_ui.dart';

/// Boxed cells like the ones on a paper form: a small label with its value under it.
/// Two or three in a row when there is room, one under the other on a phone.
class RecordCells extends StatelessWidget {
  const RecordCells(this.cells, {super.key});

  /// Label and value. A null value reads "Not given".
  final List<(String, String?)> cells;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final across = (box.maxWidth / (220 * scale)).floor().clamp(1, 3);
      final width = (box.maxWidth - (across - 1) * 8) / across;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, value) in cells)
            SizedBox(
              // A long value gets the whole row.
              width: (value?.length ?? 0) > 60 ? box.maxWidth : width,
              child: _Cell(label, value),
            ),
        ],
      );
    },
  );
}

class _Cell extends StatelessWidget {
  const _Cell(this.label, this.value);

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outline.withValues(alpha: .5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          Text(
            value ?? 'Not given',
            style: value == null
                ? text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)
                : text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// A table with a tinted heading row. On a narrow screen each row becomes a small block with its labels.
class RecordTable extends StatelessWidget {
  const RecordTable({super.key, required this.columns, required this.rows});

  final List<String> columns;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final line = BorderSide(color: scheme.outline.withValues(alpha: .5));
    final head = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w700);
    Widget pad(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: child);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.fromBorderSide(line),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
          if (box.maxWidth < 130 * scale * columns.length) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, r) in rows.indexed)
                  Container(
                    decoration: BoxDecoration(border: i == 0 ? null : Border(top: line)),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (c, v) in r.indexed) ...[
                          Text(columns[c], style: head),
                          Text(v, style: text.bodyLarge),
                          if (c < r.length - 1) const SizedBox(height: 6),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          }
          return Table(
            border: TableBorder(horizontalInside: line),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                decoration: BoxDecoration(color: scheme.surfaceContainerHigh),
                children: [for (final c in columns) pad(Text(c, style: head))],
              ),
              for (final r in rows) TableRow(children: [for (final v in r) pad(Text(v, style: text.bodyLarge))]),
            ],
          );
        },
      ),
    );
  }
}
