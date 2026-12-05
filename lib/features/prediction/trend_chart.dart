import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../data/models/forecast.dart';
import '../../data/models/reports.dart';
import '../reports/widgets/charts.dart';

/// Colour of the forecast: the amber already used in the app, with a dashed line so it never relies on colour.
Color forecastColor(BuildContext context) => Theme.of(context).extension<QueueStatusColors>()!.called;

/// Weekly cases in three parts, left to right: past weeks, the weeks kept for testing, the weeks ahead.
class TrendChart extends StatefulWidget {
  const TrendChart({super.key, required this.weeks, required this.forecast, this.height = 340});

  final List<WeekPoint> weeks;
  final Forecast forecast;
  final double height;

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  int? _hover;

  void _at(Offset p, double width) {
    final count = widget.weeks.length + widget.forecast.next.length;
    final step = (width - _TrendPainter.left - _TrendPainter.right) / (count - 1);
    final i = ((p.dx - _TrendPainter.left) / step).round();
    final next = i < 0 || i >= count ? null : i;
    if (next != _hover) setState(() => _hover = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = widget.weeks.last;
    return Semantics(
      image: true,
      label:
          'Line chart of ${widget.weeks.length} weeks of simulated cases. Last week ${last.cases}. '
          'Forecast of the next weeks: ${widget.forecast.next.map((v) => '${v.round()}').join(', ')}.',
      child: LayoutBuilder(
        builder: (context, box) => MouseRegion(
          onHover: (e) => _at(e.localPosition, box.maxWidth),
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapDown: (e) => _at(e.localPosition, box.maxWidth),
            child: GrowIn(
              builder: (context, t) => CustomPaint(
                size: Size(box.maxWidth, widget.height),
                painter: _TrendPainter(
                  widget.weeks,
                  widget.forecast,
                  theme.colorScheme,
                  theme.textTheme.bodySmall!,
                  forecastColor(context),
                  _hover,
                  t,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.weeks, this.forecast, this.scheme, this.style, this.ahead, this.hover, this.t);

  static const left = 40.0, right = 18.0, bottom = 28.0, above = 34.0;

  final List<WeekPoint> weeks;
  final Forecast forecast;
  final ColorScheme scheme;
  final TextStyle style;
  final Color ahead;
  final int? hover;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final n = weeks.length, count = n + forecast.next.length, test = n - ForecastRules.testWeeks;
    final most = [...weeks.map((w) => w.cases.toDouble()), ...forecast.next, ...forecast.testChosen].reduce(math.max);
    final step = axisStep(most), topValue = math.max(step, (most / step).ceil() * step);
    final base = size.height - bottom, h = base - above;
    final dx = (size.width - left - right) / (count - 1);
    double x(num i) => left + dx * i;
    double y(num v) => base - h * v / topValue;
    final label = style.copyWith(color: scheme.onSurfaceVariant, fontSize: 14);

    // Three parts, named at the top: the last two in the middle of their band.
    final testStart = x(test - 0.5), nextStart = x(n - 0.5);
    void part(double from, double to, Color wash, String name) {
      canvas.drawRect(Rect.fromLTRB(from, 0, to, base), Paint()..color = wash);
      final full = chartText('$name weeks', label.copyWith(fontWeight: FontWeight.w700));
      final tp = full.width + 8 < to - from ? full : chartText(name, label.copyWith(fontWeight: FontWeight.w700));
      if (tp.width + 4 < to - from) tp.paint(canvas, Offset((from + to - tp.width) / 2, 6));
    }

    chartText('Past weeks', label.copyWith(fontWeight: FontWeight.w700)).paint(canvas, const Offset(left, 6));
    part(testStart, nextStart, scheme.surfaceContainerHigh, 'Test');
    part(nextStart, size.width, ahead.withValues(alpha: 0.12), 'Next');

    final grid = Paint()..color = scheme.outlineVariant;
    for (var v = 0.0; v <= topValue + 1e-9; v += step) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), grid);
      final tp = chartText('${v.round()}', label);
      tp.paint(canvas, Offset(left - 8 - tp.width, y(v) - tp.height / 2));
    }
    // Week numbers start again each January, so each label carries its year: "Wk 9 '26".
    final every = math.max(1, (96 / dx).ceil());
    for (var i = 0; i < n; i += every) {
      final tp = chartText("Wk ${weeks[i].week} '${'${weeks[i].year % 100}'.padLeft(2, '0')}", label);
      tp.paint(canvas, Offset(math.max(0, x(i) - tp.width / 2), base + 7));
    }

    Path line(Iterable<(double, double)> points) {
      final path = Path();
      for (final (i, p) in points.indexed) {
        i == 0 ? path.moveTo(p.$1, p.$2) : path.lineTo(p.$1, p.$2);
      }
      return path;
    }

    Paint stroke(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = c;

    final actual = line([for (final (i, w) in weeks.indexed) (x(i), y(w.cases))]);
    final metric = actual.computeMetrics().firstOrNull;
    if (metric != null) canvas.drawPath(metric.extractPath(0, metric.length * t), stroke(scheme.primary));
    if (t == 1) {
      _dashed(canvas, line([for (final (i, v) in forecast.testChosen.indexed) (x(test + i), y(v))]), stroke(ahead));
      _dashed(
        canvas,
        line([(x(n - 1), y(weeks.last.cases)), for (final (i, v) in forecast.next.indexed) (x(n + i), y(v))]),
        stroke(ahead),
      );
      _dot(canvas, Offset(x(n - 1), y(weeks.last.cases)), scheme.primary);
      for (final (i, v) in forecast.next.indexed) {
        _dot(canvas, Offset(x(n + i), y(v)), ahead);
      }
      final end = chartText(
        // Cases are whole people.
        '${forecast.next.last.round()}',
        label.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w700),
      );
      end.paint(canvas, Offset(size.width - end.width - 4, y(forecast.next.last) - end.height - 8));
    }

    if (hover != null && hover! < count) {
      final i = hover!;
      canvas.drawLine(Offset(x(i), above), Offset(x(i), base), Paint()..color = scheme.onSurfaceVariant);
      final lines = <String>[];
      double at;
      if (i < n) {
        final w = weeks[i];
        lines.addAll(['Week ${w.week}, ${w.year}', '${w.cases} simulated cases']);
        if (i >= test) lines.add('${forecast.testChosen[i - test].round()} forecast in the test');
        at = y(w.cases);
      } else {
        final v = forecast.next[i - n];
        lines.addAll(['${i - n + 1} ${i == n ? 'week' : 'weeks'} ahead', '${v.round()} forecast']);
        at = y(v);
      }
      _dot(canvas, Offset(x(i), at), i < n ? scheme.primary : ahead, 6);
      paintTip(canvas, size, lines, Offset(x(i), at), scheme, style);
    }
  }

  void _dot(Canvas canvas, Offset at, Color c, [double r = 4]) => canvas
    ..drawCircle(at, r + 2, Paint()..color = scheme.surfaceContainerLow)
    ..drawCircle(at, r, Paint()..color = c);

  void _dashed(Canvas canvas, Path path, Paint paint) {
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.weeks != weeks || old.forecast != forecast || old.hover != hover || old.t != t || old.scheme != scheme;
}

/// Weekly line without axes, for the list of diagnosis categories.
class Sparkline extends StatelessWidget {
  const Sparkline(this.values, {super.key});

  final List<int> values;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, 30),
    painter: _SparkPainter(values, Theme.of(context).colorScheme.primary),
  );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color);

  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final most = math.max(1, values.reduce(math.max));
    final path = Path();
    for (final (i, v) in values.indexed) {
      final p = Offset(size.width * i / (values.length - 1), size.height - 2 - (size.height - 4) * v / most);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values || old.color != color;
}
