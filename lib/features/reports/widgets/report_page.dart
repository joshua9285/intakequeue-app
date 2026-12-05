import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/widgets/page_parts.dart';
import '../../../data/models/reports.dart';
import 'charts.dart';
import '../../../core/widgets/paragraph.dart';

/// Today at the RHU (Philippine time).
DateTime rhuToday() {
  final p = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(p.year, p.month, p.day);
}

/// 1 decimal below 10, none above: "4.5", "12". A dash when there is no record.
String minutesLabel(double? m) =>
    m == null ? '–' : '${m < 10 ? m.toStringAsFixed(1).replaceAll('.0', '') : m.round()} min';

String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

/// "12,345".
String thousands(int n) => '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

enum Period {
  today('Today', 1),
  week('Last 7 days', 7),
  month('Last 30 days', 30),
  quarter('Last 90 days', 90),
  year('Year', 0),
  all('All years', 0),
  custom('Choose dates', 0);

  const Period(this.label, this.days);
  final String label;
  final int days;
}

/// The chosen dates, both included.
class DateSpan {
  DateSpan.of(this.period) : to = rhuToday(), from = _back(rhuToday(), period.days - 1);
  const DateSpan.custom(this.from, this.to) : period = Period.custom;

  /// A whole year, up to today.
  DateSpan.year(int year)
    : period = Period.year,
      from = DateTime(year),
      to = DateTime(year + 1).isAfter(rhuToday()) ? rhuToday() : DateTime(year, 12, 31);

  /// Every year of a simulated dataset together.
  DateSpan.all() : period = Period.all, from = DateTime(2000), to = rhuToday();

  /// What a screen shows after the data is changed: every year of simulated data, or the last month of records.
  DateSpan.startOf(ReportData data)
    : period = data.isSimulated ? Period.all : Period.month,
      from = data.isSimulated ? DateTime(2000) : _back(rhuToday(), Period.month.days - 1),
      to = rhuToday();

  static DateTime _back(DateTime d, int days) => DateTime(d.year, d.month, d.day - days);

  final Period period;
  final DateTime from, to;

  bool get isOneDay => from == to;
  String get label => switch (period) {
    Period.year => 'Year ${from.year}',
    Period.all => 'All years',
    _ => isOneDay ? Fmt.date(from) : '${Fmt.date(from)} to ${Fmt.date(to)}',
  };
}

/// Frame of the three report pages: title, filters in one row, then the content on the full width.
class ReportPage extends StatelessWidget {
  const ReportPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.filters,
    required this.children,
    this.actions = const [],
    this.filterShares,
  });

  final String title, subtitle;
  final List<Widget> filters, actions, children;

  /// How much of the row each filter takes when they all fit on one row, such as (1, 2, 1) so a long
  /// diagnosis category is not cut off. Equal shares when not given.
  final List<int>? filterShares;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 640;
        const gap = 12.0;
        final perRow = box.maxWidth >= 900 ? filters.length : (narrow ? 1 : 2);
        final inner = box.maxWidth - (narrow ? 32 : 56);
        final filterWidth = ((inner - gap * (perRow - 1)) / perRow).clamp(0.0, double.infinity);
        final shares = filterShares;
        double widthOf(int i) {
          if (shares == null || perRow != filters.length) return filterWidth;
          final all = shares.fold(0, (a, b) => a + b);
          return ((inner - gap * (perRow - 1)) * shares[i] / all).clamp(0.0, double.infinity);
        }

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(narrow ? 16 : 28, 24, narrow ? 16 : 28, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 24,
                runSpacing: 12,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(header: true, child: Text(title, style: text.headlineLarge)),
                        const SizedBox(height: 4),
                        Paragraph(subtitle, style: text.bodyLarge),
                      ],
                    ),
                  ),
                  Wrap(spacing: 12, runSpacing: 8, children: actions),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [for (final (i, f) in filters.indexed) SizedBox(width: widthOf(i), child: f)],
              ),
              const SizedBox(height: 20),
              ...children,
            ],
          ),
        );
      },
    );
  }
}

/// Period dropdown; "Choose dates" opens the calendar.
class PeriodFilter extends StatefulWidget {
  const PeriodFilter({super.key, required this.span, required this.onChanged, this.years = const []});

  final DateSpan span;
  final ValueChanged<DateSpan> onChanged;

  /// Years that can be chosen one by one or together (simulated data).
  final List<int> years;

  @override
  State<PeriodFilter> createState() => _PeriodFilterState();
}

class _PeriodFilterState extends State<PeriodFilter> {
  int _try = 0;

  Future<void> _pick((Period, int)? choice) async {
    if (choice == null) return;
    final (p, year) = choice;
    if (p == Period.all) return widget.onChanged(DateSpan.all());
    if (p == Period.year) return widget.onChanged(DateSpan.year(year));
    if (p != Period.custom) return widget.onChanged(DateSpan.of(p));
    final today = rhuToday();
    final chosen = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: today,
      initialDateRange: DateTimeRange(start: widget.span.from, end: widget.span.to),
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (!mounted) return;
    // Closing the calendar puts the dropdown back to the period still shown.
    chosen == null ? setState(() => _try++) : widget.onChanged(DateSpan.custom(chosen.start, chosen.end));
  }

  @override
  Widget build(BuildContext context) {
    final span = widget.span;
    return AppDropdown<(Period, int)>(
      key: ValueKey((span.period, span.from, _try, widget.years.length)),
      label: 'Period',
      value: (span.period, span.period == Period.year ? span.from.year : 0),
      items: [
        if (widget.years.isNotEmpty || span.period == Period.all) ((Period.all, 0), Period.all.label),
        for (final y in {...widget.years, if (span.period == Period.year) span.from.year}.toList().reversed)
          ((Period.year, y), 'Year $y'),
        for (final p in Period.values)
          if (p != Period.all && p != Period.year) ((p, 0), p.label),
      ],
      onChanged: _pick,
    );
  }
}

class DataFilter extends StatelessWidget {
  const DataFilter({super.key, required this.choices, required this.value, required this.onChanged});

  final List<ReportData> choices;
  final ReportData value;
  final ValueChanged<ReportData> onChanged;

  @override
  Widget build(BuildContext context) => AppDropdown<ReportData>(
    key: ValueKey((value, choices.length)),
    label: 'Data',
    value: value,
    items: [for (final c in choices) (c, c.name)],
    onChanged: (c) => c == null ? null : onChanged(c),
  );
}

/// Day, week, month or year.
class GrainPicker extends StatelessWidget {
  const GrainPicker({super.key, required this.value, required this.onChanged, this.off = const {}});

  final Grain value;
  final ValueChanged<Grain> onChanged;

  /// Choices that cannot be used here.
  final Set<Grain> off;

  @override
  Widget build(BuildContext context) => SegmentedButton<Grain>(
    segments: [for (final g in Grain.values) ButtonSegment(value: g, label: Text(g.label), enabled: !off.contains(g))],
    selected: {value},
    showSelectedIcon: false,
    style: const ButtonStyle(visualDensity: VisualDensity.compact),
    onSelectionChanged: (s) => onChanged(s.first),
  );
}

/// Columns of the totals of each day, week, month or year.
List<ColumnPoint> grainPoints(Grain grain, Iterable<(DateTime, int)> days) => [
  for (final (d, n) in grain.total(days))
    switch (grain) {
      Grain.day => ColumnPoint(Fmt.date(d).replaceAll(' ${d.year}', ''), Fmt.date(d), n),
      Grain.week => ColumnPoint(Fmt.date(d).replaceAll(' ${d.year}', ''), 'Week of ${Fmt.date(d)}', n),
      Grain.month => ColumnPoint(
        d.month == 1 ? '${d.year}' : monthNames[d.month - 1],
        '${monthNames[d.month - 1]} ${d.year}',
        n,
      ),
      Grain.year => ColumnPoint('${d.year}', '${d.year}', n),
    },
];

const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// A titled surface. Only charts and tables sit in one.
class ReportPanel extends StatelessWidget {
  const ReportPanel({super.key, required this.title, this.note, this.trailing, required this.child});

  final String title;
  final String? note;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                Semantics(header: true, child: Text(title, style: text.titleLarge)),
                ?trailing,
              ],
            ),
            if (note != null) Paragraph(note!, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

/// Two parts side by side when there is room, sharing the width by [flex].
class ReportRow extends StatelessWidget {
  const ReportRow(this.first, this.second, {super.key, this.flex = (1, 1), this.breakAt = 860});

  final Widget first, second;
  final (int, int) flex;
  final double breakAt;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < breakAt) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 16), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: flex.$1, child: first),
          const SizedBox(width: 16),
          Expanded(flex: flex.$2, child: second),
        ],
      );
    },
  );
}

/// Shown on every figure that comes from a simulated dataset.
class SimulatedNotice extends StatelessWidget {
  const SimulatedNotice({super.key});

  @override
  Widget build(BuildContext context) => const ReportNotice(
    icon: Icons.science_outlined,
    text: 'Simulated data. Not real patients and not real counts of RHU Luisiana.',
  );
}

class ReportNotice extends StatelessWidget {
  const ReportNotice({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onPrimaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nothing to show: what happened and the way on. Never a row of zeros.
class ReportMessage extends StatelessWidget {
  const ReportMessage({super.key, required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title, message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 16),
        child: Column(
          children: [
            Icon(icon, size: 44, color: scheme.primary),
            const SizedBox(height: 12),
            Text(title, style: text.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message, style: text.bodyLarge, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

class ReportLoading extends StatelessWidget {
  const ReportLoading({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading the report',
    liveRegion: true,
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(minHeight: 4),
        SizedBox(height: 20),
        SkeletonBlock(height: 112),
        SizedBox(height: 20),
        SkeletonBlock(height: 280),
      ],
    ),
  );
}

/// A table that scrolls sideways when the screen is narrow. The first column is text, the rest are numbers.
class ReportTable extends StatefulWidget {
  const ReportTable({super.key, required this.columns, required this.rows});

  final List<String> columns;
  final List<List<String>> rows;

  @override
  State<ReportTable> createState() => _ReportTableState();
}

class _ReportTableState extends State<ReportTable> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const tabular = [FontFeature.tabularFigures()];
    // A table wider than its panel scrolls sideways, with the scrollbar always in view so no column is
    // hidden without anyone noticing.
    return LayoutBuilder(
      builder: (context, box) => Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: DataTable(
              headingRowHeight: 44,
              dataRowMinHeight: 46,
              dataRowMaxHeight: 56,
              horizontalMargin: 4,
              columnSpacing: 24,
              headingTextStyle: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              dataTextStyle: text.bodyMedium?.copyWith(fontFeatures: tabular),
              columns: [for (final (i, c) in widget.columns.indexed) DataColumn(label: Text(c), numeric: i > 0)],
              rows: [
                for (final r in widget.rows) DataRow(cells: [for (final c in r) DataCell(Text(c))]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

