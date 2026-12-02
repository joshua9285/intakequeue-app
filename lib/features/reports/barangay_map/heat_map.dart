import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/luisiana_shapes.dart';
import '../../../data/models/reports.dart';
import '../widgets/charts.dart';

/// Five steps of the team teal, few to many. The map is always "stronger colour = more patients".
class HeatScale {
  HeatScale(int max, this.dark) : step = math.max(1, (max / 5).ceil()), steps = math.max(1, math.min(5, max));

  final bool dark;
  final int step, steps;

  static const _light = [Color(0xFF7FBAC6), Color(0xFF559BAD), Color(0xFF2E7E95), Color(0xFF1F5F73), Color(0xFF123F4D)];
  static const _dark = [Color(0xFF3A7486), Color(0xFF508FA1), Color(0xFF6CABBA), Color(0xFF93C9D4), Color(0xFFC6E6EC)];

  List<Color> get colors => dark ? _dark : _light;

  int classOf(int patients) => ((patients - 1) ~/ step).clamp(0, 4);

  Color color(int patients) => colors[classOf(patients)];

  /// Text inside a filled shape.
  Color ink(int patients) => color(patients).computeLuminance() > 0.24 ? const Color(0xFF0B1A20) : Colors.white;

  String range(int i) {
    final a = i * step + 1, b = (i + 1) * step;
    return a == b ? '$a' : '$a–$b';
  }
}

/// The barangays coloured by patients, with the town center drawn larger below because its zones are tiny.
class HeatMap extends StatefulWidget {
  const HeatMap({
    super.key,
    required this.totals,
    required this.scale,
    required this.selected,
    required this.hovered,
    required this.onSelect,
  });

  final Map<String, BarangayTotal> totals;
  final HeatScale scale;
  final String? selected;

  /// Shared with the list beside the map, so pointing at either marks both.
  final ValueNotifier<String?> hovered;
  final ValueChanged<String?> onSelect;

  static const mapHeight = 660.0;

  @override
  State<HeatMap> createState() => _HeatMapState();
}

class _HeatMapState extends State<HeatMap> {
  String? _at(Offset p, double width) {
    final q = p * (luisianaWidth / width);
    for (final b in luisianaBarangays.where((b) => b.inTown)) {
      if (_insetPath(b).contains(q)) return b.name;
    }
    for (final b in luisianaBarangays) {
      if (_path(b).contains(q)) return b.name;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      image: true,
      label: 'Map of Luisiana coloured by patients. The same numbers are in the list and the table.',
      child: AspectRatio(
        aspectRatio: luisianaWidth / HeatMap.mapHeight,
        child: LayoutBuilder(
          builder: (context, box) => ValueListenableBuilder(
            valueListenable: widget.hovered,
            builder: (context, hovered, _) => MouseRegion(
              cursor: hovered == null ? MouseCursor.defer : SystemMouseCursors.click,
              onHover: (e) => widget.hovered.value = _at(e.localPosition, box.maxWidth),
              onExit: (_) => widget.hovered.value = null,
              child: GestureDetector(
                onTapUp: (e) {
                  final name = _at(e.localPosition, box.maxWidth);
                  widget.onSelect(name == widget.selected ? null : name);
                },
                child: GrowIn(
                  builder: (context, t) => CustomPaint(
                    painter: _HeatPainter(
                      widget.totals,
                      widget.scale,
                      theme.colorScheme,
                      theme.textTheme.bodySmall!,
                      widget.selected,
                      hovered,
                      t,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Path _path(BarangayShape b, [Offset Function(double x, double y)? move]) {
  final at = move ?? Offset.new;
  final points = [for (var i = 0; i < b.points.length; i += 2) at(b.points[i], b.points[i + 1])];
  return Path()..addPolygon(points, true);
}

/// The town center (x 334 to 389, y 245 to 270) inside [_inset].
const _town = Rect.fromLTRB(328, 240, 395, 275);
const _inset = Rect.fromLTRB(575, 458, 990, 650);
const _zoom = 6.6;
Offset _toInset(double x, double y) =>
    Offset(_inset.center.dx + (x - 361.5) * _zoom, _inset.center.dy + 10 + (y - 257.4) * _zoom);
Path _insetPath(BarangayShape b) => _path(b, _toInset);

class _HeatPainter extends CustomPainter {
  _HeatPainter(this.totals, this.scale, this.scheme, this.style, this.selected, this.hovered, this.t);

  final Map<String, BarangayTotal> totals;
  final HeatScale scale;
  final ColorScheme scheme;
  final TextStyle style;
  final String? selected, hovered;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / luisianaWidth;
    Offset toScreen(Offset p) => p * s;
    final none = scheme.surfaceContainerHigh;
    final gap = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2 / s
      ..color = scheme.surfaceContainerLow;

    void shape(Path path, BarangayShape b) {
      // A count too small to show is still not "none": it takes the lightest step.
      final total = totals[b.name] ?? const BarangayTotal();
      final n = math.max(total.patients, total.hidden ? 1 : 0);
      final fill = n == 0 ? none : Color.lerp(none, scale.color(n), t)!;
      canvas
        ..drawPath(path, Paint()..color = fill)
        ..drawPath(path, gap);
    }

    void ring(Path path, double width) => canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width / s
        ..color = scheme.onSurface,
    );

    canvas
      ..save()
      ..scale(s);
    // Zones in place are too small for numbers; they are drawn again in the inset.
    for (final b in luisianaBarangays) {
      shape(_path(b), b);
    }
    // Where the inset comes from.
    final frame = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / s
      ..color = scheme.onSurfaceVariant;
    final box = RRect.fromRectAndRadius(_inset, const Radius.circular(10));
    canvas
      ..drawRRect(RRect.fromRectAndRadius(_town, const Radius.circular(5)), frame)
      ..drawLine(_town.bottomRight, _inset.topLeft + const Offset(3, 3), frame)
      ..drawRRect(box, Paint()..color = scheme.surfaceContainerLow)
      ..drawRRect(box, frame);
    for (final b in luisianaBarangays.where((b) => b.inTown)) {
      shape(_insetPath(b), b);
    }
    for (final b in luisianaBarangays) {
      if (b.name != selected && b.name != hovered) continue;
      ring(_path(b), b.name == selected ? 3 : 2);
      if (b.inTown) ring(_insetPath(b), b.name == selected ? 3 : 2);
    }
    canvas.restore();

    final label = style.copyWith(fontSize: (13 * s * 1.25).clamp(9.0, 15.0), height: 1.1);
    chartText(
      s < 0.5 ? 'Town center' : 'Town center, enlarged',
      label.copyWith(color: scheme.onSurfaceVariant),
    ).paint(canvas, toScreen(_inset.topLeft) + Offset(12 * s, 8 * s));
    for (final b in luisianaBarangays) {
      final total = totals[b.name] ?? const BarangayTotal();
      _label(canvas, b, total, s, label);
    }
    final named = hovered ?? selected;
    final b = named == null ? null : luisianaBarangays.where((b) => b.name == named).firstOrNull;
    if (b != null) {
      final total = totals[b.name] ?? const BarangayTotal();
      paintTip(
        canvas,
        size,
        [
          b.name,
          if (total.isEmpty)
            'No records'
          else if (total.patients == 0)
            'Few patients, count hidden'
          else
            '${total.label} ${total.label == '1' ? 'patient' : 'patients'}',
        ],
        toScreen(b.inTown ? _toInset(b.x, b.y) : Offset(b.x, b.y)) - const Offset(0, 14),
        scheme,
        style,
      );
    }
  }

  /// Name and number where both fit inside the shape, else the number alone, else nothing (hover shows it).
  void _label(Canvas canvas, BarangayShape b, BarangayTotal total, double s, TextStyle label) {
    final color = total.isEmpty || t < 0.5 ? scheme.onSurface : scale.ink(math.max(1, total.patients));
    final name = chartText(b.inTown ? b.name.replaceAll('Zone ', 'Z') : b.name, label.copyWith(color: color));
    final value = chartText(
      total.isEmpty ? '' : total.label,
      label.copyWith(color: color, fontWeight: FontWeight.w700, fontSize: label.fontSize! * 1.2),
    );
    final path = b.inTown ? _insetPath(b) : _path(b);
    final center = b.inTown ? _toInset(b.x, b.y) : Offset(b.x, b.y);
    for (final lines in [
      [name, if (!total.isEmpty) value],
      if (!total.isEmpty) [value],
    ]) {
      final box = Size(lines.map((l) => l.width).reduce(math.max) + 2, lines.fold(0, (h, l) => h + l.height));
      final at = _spot(path, center, box / s, b.inTown);
      if (at == null) continue;
      var y = at.dy * s - box.height / 2;
      for (final l in lines) {
        l.paint(canvas, Offset(at.dx * s - l.width / 2, y));
        y += l.height;
      }
      return;
    }
  }

  /// The place nearest the middle of [path] where a box fits inside it, off the line to the enlarged town.
  static Offset? _spot(Path path, Offset center, Size box, bool inTown) {
    const a = _town, z = _inset;
    final line = [for (var i = 0; i <= 40; i++) Offset.lerp(a.bottomRight, z.topLeft, i / 40)!];
    bool fits(Offset at) {
      final r = Rect.fromCenter(center: at, width: box.width, height: box.height);
      return [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight, r.centerLeft, r.centerRight].every(path.contains) &&
          (inTown || (!r.overlaps(a) && !line.any(r.contains)));
    }

    if (fits(center)) return center;
    final bounds = path.getBounds();
    Offset? best;
    for (var i = 1; i < 24; i++) {
      for (var j = 1; j < 24; j++) {
        final at = Offset(bounds.left + bounds.width * i / 24, bounds.top + bounds.height * j / 24);
        final closer = best == null || (at - center).distanceSquared < (best - center).distanceSquared;
        if (closer && fits(at)) best = at;
      }
    }
    return best;
  }

  @override
  bool shouldRepaint(_HeatPainter old) =>
      old.totals != totals || old.selected != selected || old.hovered != hovered || old.t != t || old.scheme != scheme;
}

/// What each colour means.
class HeatLegend extends StatelessWidget {
  const HeatLegend({super.key, required this.scale});

  final HeatScale scale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    Widget swatch(Color c, String label) => Flexible(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 58),
        margin: const EdgeInsets.only(right: 2),
        child: Column(
          children: [
            Container(height: 14, color: c),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: text.bodySmall),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          scale.dark ? 'Patients: brighter means more' : 'Patients: darker means more',
          style: text.bodySmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            swatch(scheme.surfaceContainerHigh, 'None'),
            for (var i = 0; i < scale.steps; i++) swatch(scale.colors[i], scale.range(i)),
          ],
        ),
      ],
    );
  }
}
