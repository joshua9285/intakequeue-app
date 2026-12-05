import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/formatting.dart';
import '../../../data/models/reports.dart';
import '../widgets/charts.dart';
import '../widgets/report_page.dart';
import '../../../core/widgets/paragraph.dart';

/// A table of services by year: one row a service, then the total.
List<List<Object?>> yearRows(List<MonthCount> months, {required String total}) {
  final years = {for (final m in months) m.year}.toList()..sort();
  final counts = <(String, int), int>{};
  for (final m in months) {
    for (final key in [(m.service, m.year), (m.service, 0), (total, m.year), (total, 0)]) {
      counts[key] = (counts[key] ?? 0) + m.patients;
    }
  }
  final services = {for (final m in months) m.service}.toList()
    ..sort((a, b) => counts[(b, 0)]!.compareTo(counts[(a, 0)]!));
  return [
    ['Service', ...years, 'All years'],
    for (final s in [total, ...services])
      [
        s,
        for (final y in [...years, 0]) counts[(s, y)] ?? 0,
      ],
  ];
}

/// Each year by itself and all years together (simulated data).
class CompareYears extends StatefulWidget {
  const CompareYears(this.months, {super.key, this.service});

  final List<MonthCount> months;

  /// Null for all services.
  final String? service;

  @override
  State<CompareYears> createState() => _CompareYearsState();
}

class _CompareYearsState extends State<CompareYears> {
  /// Zero is all years.
  int _year = 0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final last = widget.months.map((m) => m.lastDay).reduce((a, b) => b.isAfter(a) ? b : a);
    final kept = [
      for (final m in widget.months)
        if (widget.service == null || m.service == widget.service) m,
    ];
    final years = {for (final m in widget.months) m.year}.toList()..sort();
    final byMonth = {for (final y in years) y: List<int?>.filled(12, null)};
    for (final m in kept) {
      byMonth[m.year]![m.month - 1] = (byMonth[m.year]![m.month - 1] ?? 0) + m.patients;
    }
    final totals = {for (final y in years) y: byMonth[y]!.fold<int>(0, (t, n) => t + (n ?? 0))};
    final partial = last.month < 12 ? '${last.year} is only up to ${Fmt.date(last)}. ' : '';
    final what = widget.service ?? 'All services';
    final rows = yearRows(widget.months, total: 'All services');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text('Compare the years', style: text.headlineSmall)),
        const SizedBox(height: 4),
        Paragraph('Every year of the dataset, whatever the period above.', style: text.bodyMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final y in [0, ...years])
              ChoiceChip(
                label: Text(y == 0 ? 'All years' : '$y'),
                selected: _year == y,
                onSelected: (_) => setState(() => _year = y),
              ),
          ],
        ),
        const SizedBox(height: 12),
        ReportRow(
          ReportPanel(
            title: _year == 0
                ? '${thousands(totals.values.fold(0, (a, b) => a + b))} patients in ${years.length} years'
                : '${thousands(totals[_year]!)} patients in $_year',
            note: '$what, each year. $partial',
            child: ColumnChart(
              unit: 'patients',
              points: [
                for (final y in years)
                  ColumnPoint('$y', y == last.year ? '$y, to ${Fmt.date(last)}' : '$y', totals[y]!),
              ],
            ),
          ),
          ReportPanel(
            title: 'Month by month',
            note: _year == 0
                ? '$what. The thick line is the average of all years.'
                : '$what. The thick line is $_year; the others are behind it.',
            child: YearLines(byMonth: byMonth, year: _year),
          ),
          flex: const (5, 7),
        ),
        const SizedBox(height: 16),
        ReportPanel(
          title: 'Services by year',
          note: 'Patients by the service they came for. $partial',
          child: ReportTable(
            columns: [for (final c in rows.first) '$c'],
            rows: [
              for (final r in rows.skip(1)) [for (final c in r) c is int ? thousands(c) : '$c'],
            ],
          ),
        ),
      ],
    );
  }
}

/// One line a year over the twelve months, with one of them (or their average, year 0) in front.
class YearLines extends StatefulWidget {
  const YearLines({super.key, required this.byMonth, required this.year, this.height = 240});

  /// Null where the year has no data yet.
  final Map<int, List<int?>> byMonth;
  final int year;
  final double height;

  @override
  State<YearLines> createState() => _YearLinesState();
}

class _YearLinesState extends State<YearLines> {
  int? _hover;

  void _at(Offset p, double width) {
    final i = ((p.dx - _LinesPainter.left) / ((width - _LinesPainter.left - _LinesPainter.right) / 11)).round();
    final next = i < 0 || i > 11 ? null : i;
    if (next != _hover) setState(() => _hover = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      image: true,
      label: 'Line chart of patients in each month, one line a year. The same numbers are in the table below.',
      child: LayoutBuilder(
        builder: (context, box) => MouseRegion(
          onHover: (e) => _at(e.localPosition, box.maxWidth),
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapDown: (e) => _at(e.localPosition, box.maxWidth),
            child: CustomPaint(
              size: Size(box.maxWidth, widget.height),
              painter: _LinesPainter(
                widget.byMonth,
                widget.year,
                theme.colorScheme,
                theme.textTheme.bodySmall!,
                _hover,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LinesPainter extends CustomPainter {
  _LinesPainter(this.byMonth, this.year, this.scheme, this.style, this.hover);

  static const left = 44.0, right = 46.0, bottom = 26.0, above = 12.0;

  final Map<int, List<int?>> byMonth;
  final int year;
  final ColorScheme scheme;
  final TextStyle style;
  final int? hover;

  double? _average(int month) => averageOf([for (final v in byMonth.values) v[month]?.toDouble()]);

  @override
  void paint(Canvas canvas, Size size) {
    final most = byMonth.values.expand((v) => v).fold<int>(1, (t, n) => math.max(t, n ?? 0)).toDouble();
    final step = axisStep(most), top = math.max(step, (most / step).ceil() * step);
    final base = size.height - bottom;
    double x(int m) => left + (size.width - left - right) / 11 * m;
    double y(double v) => base - (base - above) * v / top;
    final label = style.copyWith(color: scheme.onSurfaceVariant, fontSize: 14);
    for (var v = 0.0; v <= top + 1e-9; v += step) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width - right, y(v)), Paint()..color = scheme.outlineVariant);
      final tp = chartText('${v.round()}', label);
      tp.paint(canvas, Offset(left - 8 - tp.width, y(v) - tp.height / 2));
    }
    final every = size.width < 420 ? 2 : 1;
    for (var m = 0; m < 12; m += every) {
      final tp = chartText(monthNames[m], label);
      tp.paint(canvas, Offset(x(m) - tp.width / 2, base + 6));
    }

    void line(List<double?> values, Color color, double width) {
      final path = Path();
      var started = false;
      for (final (m, v) in values.indexed) {
        if (v == null) continue;
        started ? path.lineTo(x(m), y(v)) : path.moveTo(x(m), y(v));
        started = true;
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }

    for (final e in byMonth.entries) {
      if (e.key != year) line([for (final n in e.value) n?.toDouble()], scheme.outline.withValues(alpha: 0.45), 1.4);
    }
    final front = year == 0
        ? [for (var m = 0; m < 12; m++) _average(m)]
        : [for (final n in byMonth[year]!) n?.toDouble()];
    line(front, scheme.primary, 3.2);
    final end = front.lastIndexWhere((v) => v != null);
    if (end >= 0) {
      final tp = chartText(
        year == 0 ? 'Average' : '$year',
        label.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w700, fontSize: year == 0 ? 11 : 13),
      );
      tp.paint(canvas, Offset(math.min(x(end) + 6, size.width - tp.width), y(front[end]!) - tp.height / 2));
    }

    if (hover case final m?) {
      canvas.drawLine(Offset(x(m), above), Offset(x(m), base), Paint()..color = scheme.onSurfaceVariant);
      final v = front[m];
      if (v != null) canvas.drawCircle(Offset(x(m), y(v)), 5, Paint()..color = scheme.primary);
      paintTip(
        canvas,
        size,
        [
          monthNames[m],
          for (final e in byMonth.entries) '${e.key}: ${e.value[m] ?? 'no data'}',
          if (_average(m) case final a?) 'Average: ${a.round()}',
        ],
        Offset(x(m), above + 4),
        scheme,
        style,
      );
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) =>
      old.byMonth != byMonth || old.year != year || old.hover != hover || old.scheme != scheme;
}
