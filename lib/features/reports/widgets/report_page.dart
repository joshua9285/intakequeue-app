import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../data/models/reports.dart';

/// Today at the RHU (Philippine time).
DateTime rhuToday() {
  final p = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(p.year, p.month, p.day);
}

/// 1 decimal below 10, none above: "4.5", "12". A dash when there is no record.
String minutesLabel(double? m) =>
    m == null ? '–' : '${m < 10 ? m.toStringAsFixed(1).replaceAll('.0', '') : m.round()} min';

String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

enum Period {
  today('Today', 1),
  week('Last 7 days', 7),
  month('Last 30 days', 30),
  quarter('Last 90 days', 90),
  custom('Choose dates', 0);

  const Period(this.label, this.days);
  final String label;
  final int days;
}

/// The chosen dates, both included.
class DateSpan {
  DateSpan.of(this.period) : to = rhuToday(), from = _back(rhuToday(), period.days - 1);
  const DateSpan.custom(this.from, this.to) : period = Period.custom;

  static DateTime _back(DateTime d, int days) => DateTime(d.year, d.month, d.day - days);

  final Period period;
  final DateTime from, to;

  bool get isOneDay => from == to;
  String get label => isOneDay ? Fmt.date(from) : '${Fmt.date(from)} to ${Fmt.date(to)}';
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
  });

  final String title, subtitle;
  final List<Widget> filters, actions, children;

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
                        Text(subtitle, style: text.bodyLarge),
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
                children: [for (final f in filters) SizedBox(width: filterWidth, child: f)],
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
  const PeriodFilter({super.key, required this.span, required this.onChanged});

  final DateSpan span;
  final ValueChanged<DateSpan> onChanged;

  @override
  State<PeriodFilter> createState() => _PeriodFilterState();
}

class _PeriodFilterState extends State<PeriodFilter> {
  int _try = 0;

  Future<void> _pick(Period? p) async {
    if (p == null) return;
    if (p != Period.custom) return widget.onChanged(DateSpan.of(p));
    final today = rhuToday();
    final chosen = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 3),
      lastDate: today,
      initialDateRange: DateTimeRange(start: widget.span.from, end: widget.span.to),
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (!mounted) return;
    // Closing the calendar puts the dropdown back to the period still shown.
    chosen == null ? setState(() => _try++) : widget.onChanged(DateSpan.custom(chosen.start, chosen.end));
  }

  @override
  Widget build(BuildContext context) => AppDropdown<Period>(
    key: ValueKey((widget.span.period, _try)),
    label: 'Period',
    value: widget.span.period,
    items: [for (final p in Period.values) (p, p.label)],
    onChanged: _pick,
  );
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
                Semantics(header: true, child: Text(title, style: text.headlineSmall?.copyWith(fontSize: 21))),
                ?trailing,
              ],
            ),
            if (note != null) Text(note!, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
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
  Widget build(BuildContext context) => const SizedBox(
    height: 320,
    child: Center(child: CircularProgressIndicator(semanticsLabel: 'Loading the report')),
  );
}

/// A table that scrolls sideways when the screen is narrow. The first column is text, the rest are numbers.
class ReportTable extends StatelessWidget {
  const ReportTable({super.key, required this.columns, required this.rows});

  final List<String> columns;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const tabular = [FontFeature.tabularFigures()];
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: DataTable(
            headingRowHeight: 44,
            dataRowMinHeight: 40,
            dataRowMaxHeight: 48,
            horizontalMargin: 4,
            columnSpacing: 24,
            headingTextStyle: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            dataTextStyle: text.bodyMedium?.copyWith(fontFeatures: tabular),
            columns: [for (final (i, c) in columns.indexed) DataColumn(label: Text(c), numeric: i > 0)],
            rows: [
              for (final r in rows) DataRow(cells: [for (final c in r) DataCell(Text(c))]),
            ],
          ),
        ),
      ),
    );
  }
}
