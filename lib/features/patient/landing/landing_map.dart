import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/luisiana_shapes.dart';

/// Which door of the landing page the pointer is on.
enum LandingSide { patient, staff }

/// The 23 barangays of Luisiana. Choose one, by map or by list, to draw its way to the town center.
/// Shapes only: patient counts are shown to authorized staff, never here.
class LandingMap extends StatefulWidget {
  const LandingMap({super.key, required this.side, this.height});

  final ValueNotifier<LandingSide?> side;

  /// Fixed map height on wide screens; null follows the width.
  final double? height;

  @override
  State<LandingMap> createState() => _LandingMapState();
}

class _LandingMapState extends State<LandingMap> with TickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final _route = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  int? _selected, _hovered;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _play(_intro);
  }

  @override
  void dispose() {
    _intro.dispose();
    _route.dispose();
    super.dispose();
  }

  /// Jumps to the end for people who turned animations off.
  void _play(AnimationController c) => MediaQuery.disableAnimationsOf(context) ? c.value = 1 : c.forward(from: 0);

  void _select(int? index) {
    if (index == null) return;
    setState(() => _selected = index);
    _play(_route);
  }

  int? _at(Offset p, Size size) {
    final scale = size.width / luisianaWidth;
    for (var i = 0; i < luisianaBarangays.length; i++) {
      if (_shapePath(luisianaBarangays[i], 1).contains(p / scale)) return i;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final chosen = _selected == null ? null : luisianaBarangays[_selected!];

    final map = AspectRatio(
      aspectRatio: luisianaWidth / luisianaHeight,
      child: LayoutBuilder(
        builder: (context, box) => MouseRegion(
          cursor: _hovered == null ? MouseCursor.defer : SystemMouseCursors.click,
          onHover: (e) {
            final i = _at(e.localPosition, box.biggest);
            if (i != _hovered) setState(() => _hovered = i);
          },
          onExit: (_) => setState(() => _hovered = null),
          child: GestureDetector(
            onTapUp: (e) => _select(_at(e.localPosition, box.biggest)),
            child: ValueListenableBuilder(
              valueListenable: widget.side,
              builder: (context, side, _) => CustomPaint(
                painter: _MapPainter(
                  scheme: scheme,
                  label: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
                  intro: _intro,
                  route: _route,
                  selected: _selected,
                  hovered: _hovered,
                  showAll: side == LandingSide.staff,
                  townLabel: context.tr('Town center'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          image: true,
          label: context.tr('Map of the 23 barangays of Luisiana. Use the barangay list below to choose one.'),
          child: widget.height == null
              ? map
              : SizedBox(
                  height: widget.height,
                  child: Center(child: map),
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: 300,
          child: AppDropdown<int>(
            key: ValueKey(_selected),
            label: context.tr('Find your barangay'),
            value: _selected,
            items: [for (final (i, b) in luisianaBarangays.indexed) (i, b.name)],
            onChanged: _select,
          ),
        ),
        const SizedBox(height: 4),
        Semantics(
          liveRegion: true,
          child: Text(
            switch (chosen) {
              null => context.tr('Choose a barangay on the map or in the list.'),
              BarangayShape(inTown: true) => context.tr('{name} is in the town center.', {'name': chosen.name}),
              _ => context.tr('Coming from {name}? Book before you travel to town.', {'name': chosen.name}),
            },
            textAlign: TextAlign.center,
            style: text.bodyMedium,
          ),
        ),
      ],
    );
  }
}

Path _shapePath(BarangayShape b, double scale) {
  final path = Path()..moveTo(b.points[0] * scale, b.points[1] * scale);
  for (var i = 2; i < b.points.length; i += 2) {
    path.lineTo(b.points[i] * scale, b.points[i + 1] * scale);
  }
  return path..close();
}

/// Middle of Zone 1 to 8.
final Offset _town = () {
  final zones = luisianaBarangays.where((b) => b.inTown);
  return zones.fold(Offset.zero, (sum, b) => sum + Offset(b.x, b.y)) / zones.length.toDouble();
}();

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.scheme,
    required this.label,
    required this.intro,
    required this.route,
    required this.selected,
    required this.hovered,
    required this.showAll,
    required this.townLabel,
  }) : super(repaint: Listenable.merge([intro, route]));

  final ColorScheme scheme;
  final TextStyle label;
  final Animation<double> intro, route;
  final int? selected, hovered;
  final bool showAll;
  final String townLabel;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / luisianaWidth;
    final dark = scheme.brightness == Brightness.dark;
    // One colour for every barangay, so the map cannot be read as data.
    final land = dark ? Palette.ink : Palette.sky;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.5
      ..color = dark ? Palette.night : Palette.line;

    for (final (i, b) in luisianaBarangays.indexed) {
      // Barangays appear from the town outward.
      final delay = (Offset(b.x, b.y) - _town).distance / 1100;
      final t = Curves.easeOutQuart.transform(((intro.value - delay * 0.7) / 0.5).clamp(0.0, 1.0));
      if (t == 0) continue;
      final color = i == selected
          ? (dark ? Palette.sky : Palette.teal)
          : i == hovered
          ? Color.lerp(land, Palette.teal, 0.6)!
          : b.inTown
          ? Color.lerp(land, Palette.teal, 0.8)!
          : land;
      final path = _shapePath(b, s);
      canvas
        ..drawPath(path, Paint()..color = color.withValues(alpha: t))
        ..drawPath(path, edge);
    }

    // A thin line from every barangay to the town: all of them, one health unit.
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = scheme.onSurface.withValues(alpha: selected == null ? 0.5 : 0.2);
    final reach = Curves.easeInOutCubic.transform(((intro.value - 0.4) / 0.6).clamp(0.0, 1.0));
    if (reach > 0) {
      for (final b in luisianaBarangays.where((b) => !b.inTown)) {
        final metric = _way(Offset(b.x, b.y) * s, _town * s).computeMetrics().first;
        canvas.drawPath(metric.extractPath(0, metric.length * reach), thin);
        canvas.drawCircle(Offset(b.x, b.y) * s, showAll ? 6 : 3.5, Paint()..color = scheme.onSurface);
      }
      canvas.drawCircle(_town * s, 7 * reach, Paint()..color = scheme.onSurface);
    }

    final home = selected == null ? null : luisianaBarangays[selected!];
    if (home != null) {
      final from = Offset(home.x, home.y) * s, to = _town * s;
      if (!home.inTown) {
        final metric = _way(from, to).computeMetrics().first;
        final end = metric.length * Curves.easeOutCubic.transform(route.value);
        canvas.drawPath(
          metric.extractPath(0, end),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = scheme.onSurface,
        );
        final tip = metric.getTangentForOffset(end)!.position;
        canvas.drawCircle(tip, 7, Paint()..color = scheme.onSurface);
      }
      canvas.drawCircle(
        from,
        9 + 6 * (1 - route.value),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = scheme.onSurface,
      );
    }
    final named = hovered ?? selected;
    if (named != null) _name(canvas, size, luisianaBarangays[named], s);
    if (named == null && intro.value > 0.9) _pill(canvas, size, townLabel, _town * s);
  }

  /// A gentle curve, kept inside the top edge.
  Path _way(Offset from, Offset to) {
    final top = math.min(from.dy, to.dy) - (from - to).distance * 0.18;
    return Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo((from.dx + to.dx) / 2, math.max(8, top), to.dx, to.dy);
  }

  void _name(Canvas canvas, Size size, BarangayShape b, double s) => _pill(canvas, size, b.name, Offset(b.x, b.y) * s);

  void _pill(Canvas canvas, Size size, String value, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: value,
        style: label.copyWith(color: scheme.onInverseSurface),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width + 20, h = tp.height + 8;
    final double left = (at.dx - w / 2).clamp(0.0, math.max(0.0, size.width - w));
    final top = at.dy - h - 14 < 0 ? at.dy + 14 : at.dy - h - 14;
    final box = Rect.fromLTWH(left, top, w, h);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(8)), Paint()..color = scheme.inverseSurface);
    tp.paint(canvas, box.topLeft + const Offset(10, 4));
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.scheme != scheme ||
      old.selected != selected ||
      old.hovered != hovered ||
      old.showAll != showAll ||
      old.townLabel != townLabel;
}
