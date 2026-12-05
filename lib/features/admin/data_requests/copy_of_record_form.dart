import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/app_logo.dart';
import '../widgets/record_cells.dart';
import 'copy_of_record.dart';
import '../../../core/widgets/paragraph.dart';

/// The copy of a person's data, laid out like a filled-in RHU form: letterhead, numbered sections,
/// boxed cells and tables. The text can be selected.
class CopyOfRecordForm extends StatelessWidget {
  const CopyOfRecordForm(this.copy, {super.key});

  final CopyOfRecord copy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const LogoMark(size: 48),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(CopyOfRecord.office, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    Paragraph(
                      '${CopyOfRecord.title} · RA 10173 · Prepared on ${copy.preparedOn}',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _SectionBar('1', 'Personal information'),
          RecordCells(copy.personal),
          for (final (i, t) in copy.tables.indexed) ...[
            const SizedBox(height: 24),
            _SectionBar('${i + 2}', '${t.title} (${t.rows.length})'),
            if (t.rows.isEmpty)
              Paragraph('None recorded.', style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant))
            else
              RecordTable(columns: t.columns, rows: t.rows),
          ],
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(8)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Icon(Icons.info_outline, color: scheme.secondary)),
                const SizedBox(width: 10),
                Expanded(child: Paragraph(CopyOfRecord.clinicalNote, style: text.bodyMedium)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The heading of a section, like the dark bars of a paper form.
class _SectionBar extends StatelessWidget {
  const _SectionBar(this.number, this.title);

  final String number, title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: scheme.onInverseSurface, fontWeight: FontWeight.w700);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: BorderRadius.circular(8)),
      child: Semantics(header: true, child: Text('$number. $title', style: style)),
    );
  }
}
