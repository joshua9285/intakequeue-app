import 'package:material_ui/material_ui.dart';

import '../../data/models/reports.dart';
import '../../data/repositories/reports_source.dart';
import '../reports/widgets/charts.dart';
import '../reports/widgets/report_page.dart';

/// The recorded simulated cases by day, week, month or year, one year or all of them, and every category by year.
/// Only to look at: the forecast itself is always trained on weeks.
class CaseHistory extends StatefulWidget {
  const CaseHistory({
    super.key,
    required this.source,
    required this.data,
    required this.category,
    required this.weeks,
    required this.byCategory,
    this.barangay,
  });

  final ReportsSource source;
  final ReportData data;
  final String category;
  final String? barangay;
  final List<WeekPoint> weeks;
  final Map<String, List<WeekPoint>> byCategory;

  @override
  State<CaseHistory> createState() => _CaseHistoryState();
}

class _CaseHistoryState extends State<CaseHistory> {
  /// Empty when the dataset has weeks only, or while loading.
  List<(DateTime, int)> _days = const [];
  Grain _grain = Grain.month;

  /// Zero is all years.
  int _year = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final days = await widget.source.dailyCases(widget.data, category: widget.category, barangay: widget.barangay);
      if (mounted) setState(() => _days = days);
    } on Object {
      // The weeks are still shown.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Thursday decides the year of an ISO week.
    final weeks = [
      for (final w in widget.weeks) (mondayOf(w.year, w.week).add(const Duration(days: 3, hours: 12)), w.cases),
    ];
    final days = _days.isNotEmpty ? _days : [for (final (d, n) in weeks) (DateTime(d.year, d.month, d.day), n)];
    final years = {for (final (d, _) in days) d.year}.toList()..sort();
    final year = years.contains(_year) ? _year : 0;
    final shown = [
      for (final d in days)
        if (year == 0 || d.$1.year == year) d,
    ];
    final off = {if (_days.isEmpty || year == 0) Grain.day, if (year != 0) Grain.year};
    final grain = off.contains(_grain) ? Grain.month : _grain;
    final total = shown.fold<int>(0, (t, d) => t + d.$2);
    final place = widget.barangay ?? 'All barangays';

    final yearly = {
      for (final e in widget.byCategory.entries)
        e.key: {for (final y in years) y: e.value.where((w) => w.year == y).fold<int>(0, (t, w) => t + w.cases)},
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReportPanel(
          title: '${widget.category}: ${widget.data.isSimulated ? 'simulated cases' : 'cases'} over time',
          note:
              '${widget.category}, $place, ${year == 0 ? 'all years' : '$year'}: '
              '${thousands(total)} ${widget.data.isSimulated ? 'simulated ' : ''}cases. The forecast above is trained on weeks.',
          trailing: GrainPicker(value: grain, off: off, onChanged: (g) => setState(() => _grain = g)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final y in [0, ...years])
                    ChoiceChip(
                      label: Text(y == 0 ? 'All years' : '$y'),
                      selected: year == y,
                      onSelected: (_) => setState(() => _year = y),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              ColumnChart(unit: widget.data.isSimulated ? 'simulated cases' : 'cases', points: grainPoints(grain, shown)),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ReportPanel(
          title: 'Categories by year',
          note: '$place, ${widget.data.isSimulated ? 'simulated cases' : 'cases'} by ISO week year. The last year may not be complete.',
          child: ReportTable(
            columns: ['Diagnosis category', for (final y in years) '$y', 'All years'],
            rows: [
              for (final e in yearly.entries)
                [
                  e.key,
                  for (final y in years) thousands(e.value[y]!),
                  thousands(e.value.values.fold(0, (a, b) => a + b)),
                ],
            ],
          ),
        ),
      ],
    );
  }
}
