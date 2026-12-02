import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Grows a chart in once. Skipped for people who turned animations off.
class GrowIn extends StatelessWidget {
  const GrowIn({super.key, required this.builder});

  final Widget Function(BuildContext context, double t) builder;

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? builder(context, 1)
      : TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutQuart,
          builder: (context, t, _) => builder(context, t),
        );
}

/// A clean step for an axis: 1, 2, 5, 10, 20, 50 ...
double axisStep(double max, {int lines = 4}) {
  final raw = math.max(max, 1) / lines;
  final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  for (final m in [1, 2, 5, 10]) {
    if (m * power >= raw - 1e-9) return math.max(1, m * power);
  }
  return power * 10;
}

TextPainter chartText(String value, TextStyle style, {double maxWidth = double.infinity}) => TextPainter(
  text: TextSpan(text: value, style: style),
  textDirection: TextDirection.ltr,
  maxLines: 1,
  ellipsis: '…',
)..layout(maxWidth: maxWidth);

/// Dark label box that follows the pointer, kept inside the chart.
void paintTip(Canvas canvas, Size size, List<String> lines, Offset at, ColorScheme scheme, TextStyle style) {
  final painters = [
    for (final (i, l) in lines.indexed)
      chartText(
        l,
        style.copyWith(color: scheme.onInverseSurface, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400),
      ),
  ];
  final w = painters.map((p) => p.width).reduce(math.max) + 20;
  final h = painters.fold<double>(0, (s, p) => s + p.height) + 12;
  final left = (at.dx - w / 2).clamp(0.0, math.max(0.0, size.width - w)).toDouble();
  final top = at.dy - h - 12 < 0 ? at.dy + 12 : at.dy - h - 12;
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, h), const Radius.circular(8)),
    Paint()..color = scheme.inverseSurface,
  );
  var y = top + 6;
  for (final p in painters) {
    p.paint(canvas, Offset(left + 10, y));
    y += p.height;
  }
}

class ColumnPoint {
  const ColumnPoint(this.axis, this.name, this.value);

  /// Short label under the column, and the full name in the pointer label.
  final String axis, name;
  final int value;
}

/// Columns from zero, one colour. The highest is labelled; the rest show on hover or tap.
class ColumnChart extends StatefulWidget {
  const ColumnChart({super.key, required this.points, required this.unit, this.height = 240});

  final List<ColumnPoint> points;
  final String unit;
  final double height;

  @override
  State<ColumnChart> createState() => _ColumnChartState();
}

class _ColumnChartState extends State<ColumnChart> {
  int? _hover;

  void _at(Offset p, double width) {
    final slot = (width - _ColumnPainter.left) / widget.points.length;
    final i = ((p.dx - _ColumnPainter.left) / slot).floor();
    final next = i < 0 || i >= widget.points.length ? null : i;
    if (next != _hover) setState(() => _hover = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = widget.points.reduce((a, b) => b.value > a.value ? b : a);
    return Semantics(
      image: true,
      label: 'Column chart of ${widget.unit}. Highest: ${top.value}, ${top.name}.',
      child: LayoutBuilder(
        builder: (context, box) => MouseRegion(
          onHover: (e) => _at(e.localPosition, box.maxWidth),
          onExit: (_) => setState(() => _hover = null),
          child: GestureDetector(
            onTapDown: (e) => _at(e.localPosition, box.maxWidth),
            child: GrowIn(
              builder: (context, t) => CustomPaint(
                size: Size(box.maxWidth, widget.height),
                painter: _ColumnPainter(
                  widget.points,
                  widget.unit,
                  theme.colorScheme,
                  theme.textTheme.bodySmall!,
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

class _ColumnPainter extends CustomPainter {
  _ColumnPainter(this.points, this.unit, this.scheme, this.style, this.hover, this.t);

  static const left = 34.0, bottom = 26.0, above = 24.0;

  final List<ColumnPoint> points;
  final String unit;
  final ColorScheme scheme;
  final TextStyle style;
  final int? hover;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final max = points.map((p) => p.value).reduce(math.max).toDouble();
    final step = axisStep(max), topValue = math.max(step, (max / step).ceil() * step);
    final base = size.height - bottom, h = base - above;
    final label = style.copyWith(color: scheme.onSurfaceVariant, fontSize: 13);
    final grid = Paint()..color = scheme.outlineVariant;
    for (var v = 0.0; v <= topValue + 1e-9; v += step) {
      final y = base - h * v / topValue;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      final tp = chartText('${v.round()}', label);
      tp.paint(canvas, Offset(left - 8 - tp.width, y - tp.height / 2));
    }
    final slot = (size.width - left) / points.length;
    final bar = math.min(24.0, math.max(2.0, slot * 0.62));
    final best = points.indexWhere((p) => p.value == max);
    var lastLabel = -100.0;
    for (final (i, p) in points.indexed) {
      final x = left + slot * (i + 0.5);
      final tp = chartText(p.axis, label);
      if (x - tp.width / 2 > lastLabel + 10 && x + tp.width / 2 <= size.width + 2) {
        tp.paint(canvas, Offset(x - tp.width / 2, base + 6));
        lastLabel = x + tp.width / 2;
      }
      if (p.value == 0) continue;
      final y = base - h * p.value / topValue * t;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(x - bar / 2, y, x + bar / 2, base),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()..color = hover == null || hover == i ? scheme.primary : scheme.primary.withValues(alpha: 0.45),
      );
      if (i == best && hover == null && t == 1) {
        final v = chartText('${p.value}', label.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w700));
        v.paint(canvas, Offset(x - v.width / 2, y - v.height - 2));
      }
    }
    if (hover != null && hover! < points.length) {
      final p = points[hover!];
      final y = base - h * p.value / topValue;
      paintTip(canvas, size, [p.name, '${p.value} $unit'], Offset(left + slot * (hover! + 0.5), y), scheme, style);
    }
  }

  @override
  bool shouldRepaint(_ColumnPainter old) =>
      old.points != points || old.hover != hover || old.t != t || old.scheme != scheme;
}

/// One row of a ranked list: name, bar and number. A button when [onTap] is given.
class BarRow extends StatelessWidget {
  const BarRow({
    super.key,
    required this.name,
    required this.value,
    required this.share,
    this.color,
    this.onTap,
    this.selected = false,
    this.onHover,
  });

  final String name, value;

  /// Length of the bar, 0 to 1.
  final double share;
  final Color? color;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHover;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final weight = selected ? FontWeight.w700 : FontWeight.w400;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(name, style: text.bodyMedium?.copyWith(height: 1.25, fontWeight: weight)),
              ),
              const SizedBox(width: 12),
              Text(
                value,
                style: text.bodyMedium?.copyWith(
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          GrowIn(
            builder: (context, t) => Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: (share * t).clamp(0.0, 1.0),
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: color ?? scheme.primary,
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return MergeSemantics(child: row);
    return Material(
      color: selected ? scheme.primaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        onHover: onHover,
        onFocusChange: onHover,
        child: Semantics(button: true, selected: selected, child: row),
      ),
    );
  }
}
