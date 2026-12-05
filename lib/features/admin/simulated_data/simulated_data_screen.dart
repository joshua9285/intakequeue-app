import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_notice.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../core/widgets/simulated_data_label.dart';
import '../../../data/repositories/admin_repository.dart';
import '../widgets/admin_page.dart';
import '../widgets/record_editor.dart';
import '../../../core/widgets/paragraph.dart';

/// Simulated datasets (Fig. 17). Owner: Jane Arianne A. Gaela.
///
/// The prediction panel works on simulated weekly case counts (Chapter I Definitions), never on pilot records.
/// The admin pastes a CSV of weekly counts; every row is checked (columns, barangay names, categories, year,
/// week, non-negative counts) and rows that fail are listed. Only a file with no failing row is saved, tagged as
/// a simulated dataset, apart from real patient records.
class SimulatedDataScreen extends StatefulWidget {
  const SimulatedDataScreen({super.key, required this.source});

  final AdminSource source;

  @override
  State<SimulatedDataScreen> createState() => _SimulatedDataScreenState();
}

/// What checking a pasted file found.
class CsvCheck {
  const CsvCheck(this.good, this.problems, this.rowCount);

  /// Rows ready to save (without the dataset id).
  final List<DbRow> good;

  /// "Line 4: unknown barangay 'Zone 99'".
  final List<String> problems;
  final int rowCount;
}

/// Checks a weekly-counts CSV: `barangay,category,year,week,cases` with a header line.
/// Rows copied from a spreadsheet (Excel, Google Sheets) come with tabs between the cells instead of commas,
/// and some CSV files use semicolons; the header line says which, and every line is split the same way.
/// [barangays] and [categories] map the names the RHU uses to database codes.
CsvCheck checkWeeklyCsv(
  String text, {
  required Map<String, String> barangays,
  required Map<String, String> categories,
}) {
  final lines = text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
  if (lines.isEmpty) return const CsvCheck([], ['The file is empty.'], 0);
  final first = lines.first;
  final split = first.contains('	') ? '	' : (first.contains(';') && !first.contains(',') ? ';' : ',');
  // A spreadsheet row can end in empty cells; they are not columns.
  List<String> cellsOf(String line) {
    final cells = line.split(split).map((c) => c.trim()).toList();
    while (cells.length > 5 && cells.last.isEmpty) {
      cells.removeLast();
    }
    return cells;
  }

  final header = cellsOf(first).map((h) => h.toLowerCase()).toList();
  const wanted = ['barangay', 'category', 'year', 'week', 'cases'];
  if (header.length != 5 || !wanted.every(header.contains)) {
    final missing = wanted.where((w) => !header.contains(w)).toList();
    return CsvCheck(const [], [
      'The first line names the five columns: barangay, category, year, week and cases '
          '(separated by commas, or copied from a spreadsheet). '
          '${missing.isEmpty ? 'It has ${header.length} columns.' : 'Missing: ${missing.join(', ')}.'}',
    ], 0);
  }
  final at = {for (final w in wanted) w: header.indexOf(w)};
  final good = <DbRow>[];
  final problems = <String>[];
  final seen = <String>{};
  final lowerBarangays = {for (final e in barangays.entries) e.key.toLowerCase(): e.value};
  final lowerCategories = {for (final e in categories.entries) e.key.toLowerCase(): e.value};
  for (var i = 1; i < lines.length; i++) {
    final cells = cellsOf(lines[i]);
    final n = i + 1;
    if (cells.length != 5) {
      problems.add('Line $n: expected 5 columns, found ${cells.length}');
      continue;
    }
    final barangay = lowerBarangays[cells[at['barangay']!].toLowerCase()];
    final category = lowerCategories[cells[at['category']!].toLowerCase()];
    final year = int.tryParse(cells[at['year']!]);
    final week = int.tryParse(cells[at['week']!]);
    final cases = int.tryParse(cells[at['cases']!]);
    final String? problem = barangay == null
        ? "unknown barangay '${cells[at['barangay']!]}'"
        : category == null
        ? "unknown diagnosis category '${cells[at['category']!]}'"
        : (year == null || year < 1900 || year > 2100)
        ? 'the year must be a number like 2026'
        : (week == null || week < 1 || week > 53)
        ? 'the week must be from 1 to 53'
        : (cases == null || cases < 0)
        ? 'cases must be a whole number, 0 or more'
        : !seen.add('$barangay|$category|$year|$week')
        ? 'this barangay, category and week is already in the file'
        : null;
    if (problem != null) {
      problems.add('Line $n: $problem');
    } else {
      good.add({'barangay_psgc10': barangay, 'morbidity_id': category, 'year': year, 'week': week, 'cases': cases});
    }
  }
  return CsvCheck(good, problems, lines.length - 1);
}

class _SimulatedDataScreenState extends State<SimulatedDataScreen> with LookupLoader {
  final _name = TextEditingController();
  final _csv = TextEditingController();
  CsvCheck? _check;
  bool _saving = false;

  /// What the last save did: [_saved] after it worked, [_saveError] (shown as a notice) when it did not.
  String? _saved;
  String? _saveError;
  final _datasets = GlobalKey<RecordSectionState>();

  @override
  AdminSource get lookupSource => widget.source;

  @override
  Map<String, List<String>> get lookupTables => const {
    'ref_barangay': ['barangay_name'],
    'ref_morbidity_fhsis42': ['fhsis_no'],
  };

  @override
  void initState() {
    super.initState();
    loadLookups();
  }

  @override
  void dispose() {
    _name.dispose();
    _csv.dispose();
    super.dispose();
  }

  void _validate() {
    setState(() {
      _saved = null;
      _saveError = null;
      _check = checkWeeklyCsv(
        _csv.text,
        barangays: {for (final b in lookups!['ref_barangay']!) '${b['barangay_name']}': '${b['psgc10']}'},
        categories: {
          for (final m in lookups!['ref_morbidity_fhsis42']!) '${m['disease_condition']}': '${m['morbidity_id']}',
        },
      );
    });
  }

  Future<void> _save() async {
    final check = _check;
    final name = _name.text.trim();
    if (check == null || check.problems.isNotEmpty || check.good.isEmpty) return;
    if (name.isEmpty) {
      setState(() => _saveError = 'Give the dataset a name first.');
      return;
    }
    setState(() {
      _saving = true;
      _saved = null;
      _saveError = null;
    });
    // The dataset starts switched off and is only switched on once all its counts are in, so the prediction
    // panel never reads half a dataset. If the counts fail, the dataset is deleted (its counts go with it);
    // if even that fails, it stays switched off.
    Object? id;
    try {
      final set = await widget.source.insertReturning('simulated_datasets', {
        'name': name,
        'kind': 'weekly_counts',
        'row_count': check.good.length,
        'uploaded_by': widget.source.userId,
        'description': 'Simulated weekly counts, pasted by the admin',
        'is_active': false,
      });
      id = set['id'];
      await widget.source.insertAll('simulated_weekly_counts', [
        for (final r in check.good) {...r, 'dataset_id': id},
      ]);
      await widget.source.update('simulated_datasets', {'id': id}, {'is_active': true});
      id = null;
      if (!mounted) return;
      setState(() {
        _saving = false;
        _check = null;
        _csv.clear();
        _name.clear();
        _saved = 'Saved ${check.good.length} rows as the simulated dataset "$name".';
      });
      await _datasets.currentState?.reload();
    } catch (e) {
      if (id != null) {
        try {
          await widget.source.delete('simulated_datasets', {'id': id});
        } catch (_) {
          // It stays switched off, so the prediction panel does not use it; the admin can delete it above.
        }
        await _datasets.currentState?.reload();
      }
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError =
              '${e is AdminException ? e.message : notSavedOffline} Nothing was added to the prediction panel.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final check = _check;
    return AdminPage(
      source: widget.source,
      title: 'Simulated datasets',
      subtitle: 'Weekly case counts for the possible-trends panel. Kept apart from pilot records.',
      children: [
        const Align(alignment: Alignment.centerLeft, child: SimulatedDataLabel()),
        const SizedBox(height: 16),
        RecordSection(
          key: _datasets,
          source: widget.source,
          title: 'Datasets',
          table: 'simulated_datasets',
          keyColumns: const ['id'],
          orderBy: const ['uploaded_at'],
          canAdd: false,
          canDelete: true,
          note: 'Every dataset here is simulated. Turn one off to stop the prediction panel from using it.',
          emptyText: 'No simulated dataset yet. Paste one below.',
          itemName: (r) => 'dataset "${r['name']}"',
          columns: [
            RecordColumn('Name', (r) => '${r['name']} (simulated)'),
            RecordColumn('Kind', (r) => r['kind'] == 'visits' ? 'Visits' : 'Weekly counts'),
            RecordColumn('Rows', (r) => '${r['row_count'] ?? ''}'),
            RecordColumn('Added', (r) {
              final d = DateTime.tryParse('${r['uploaded_at']}')?.toLocal();
              return d == null ? '' : Fmt.date(d);
            }),
            RecordColumn('In use', (r) => r['is_active'] == true ? 'Yes' : 'No'),
          ],
          fields: () => const [
            FieldSpec('name', 'Name', required: true),
            FieldSpec('description', 'Description', kind: FieldKind.multiline),
            FieldSpec('is_active', 'In use by the prediction panel', kind: FieldKind.flag),
          ],
        ),
        SectionCard(
          title: 'Paste weekly counts',
          children: [
            Paragraph(
              'Copy the rows from a spreadsheet, with its heading row, or from a CSV file, and paste them below. '
              'Five columns: the barangay, the diagnosis category, the year, the week number (1 to 53) and the '
              'number of cases. The heading row names them: barangay, category, year, week, cases. Barangay and '
              'category must match the Lists page. A row in a CSV file looks like:',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 6),
            Paragraph('Zone 1,Dengue,2026,12,3', style: text.bodyMedium?.copyWith(fontFamily: 'monospace')),
            const SizedBox(height: 12),
            if (lookupError != null)
              PageError(lookupError!, onRetry: loadLookups)
            else ...[
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Dataset name *'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _csv,
                minLines: 6,
                maxLines: 12,
                onChanged: (_) {
                  if (_check != null) setState(() => _check = null);
                },
                decoration: const InputDecoration(labelText: 'Weekly counts (CSV text)', alignLabelWithHint: true),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  OutlinedButton(onPressed: lookups == null ? null : _validate, child: const Text('Check the rows')),
                  FilledButton(
                    onPressed: (check != null && check.problems.isEmpty && check.good.isNotEmpty && !_saving)
                        ? _save
                        : null,
                    child: Text(_saving ? 'Saving…' : 'Save as simulated dataset'),
                  ),
                ],
              ),
              // Why Save is off, so a greyed-out button is not a mystery.
              if (check == null) ...[
                const SizedBox(height: 8),
                Paragraph(
                  'Save turns on after Check the rows finds every row valid.',
                  style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
            if (check != null) ...[
              const SizedBox(height: 12),
              if (check.problems.isEmpty)
                PageBanner('${check.good.length} rows are valid and ready to save.', icon: Icons.check_circle_outline)
              else ...[
                PageBanner(
                  '${check.problems.length} of ${check.rowCount} rows need fixing. Nothing is saved until every row is valid.',
                  icon: Icons.error_outline,
                  color: scheme.error,
                ),
                const SizedBox(height: 8),
                for (final p in check.problems.take(20)) Paragraph(p, style: text.bodyMedium),
                if (check.problems.length > 20)
                  Paragraph('…and ${check.problems.length - 20} more.', style: text.bodyMedium),
              ],
            ],
            // A failure looks like every other failure in the admin pages, and is read out; a success is calm.
            if (_saveError != null) ...[const SizedBox(height: 12), AppNotice(_saveError!)],
            if (_saved != null) ...[const SizedBox(height: 12), PageBanner(_saved!, icon: Icons.check_circle_outline)],
          ],
        ),
      ],
    );
  }
}
