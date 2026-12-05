import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/app_dropdown.dart';
import '../../../core/luisiana_shapes.dart';
import '../../../core/widgets/paragraph.dart';

/// The 23 barangays of Luisiana. Choose one, by map or by list, to zoom to it and draw its way to the town center.
/// The zoom stays inside the map. There is no dragging or wheel zoom, so the page still scrolls over the map.
/// Shapes only: patient counts are shown to authorized staff, never here.
class LandingMap extends StatefulWidget {
  const LandingMap({super.key, this.height});

  /// The most height the map may take on a wide screen.
  final double? height;

  @override
  State<LandingMap> createState() => _LandingMapState();
}

/// The whole map, in map units.
const _wholeMap = Rect.fromLTWH(0, 0, luisianaWidth, luisianaHeight);

/// The part of the map shown when zoomed to [b]: the barangay with some room around it, in the map's own proportions.
/// At most 8 times closer, so a tiny zone of the town center is still seen with its neighbours.
@visibleForTesting
Rect zoomTo(BarangayShape b) {
  final bounds = _shapePath(b).getBounds();
  final width = math.max(bounds.width, bounds.height * _wholeMap.width / _wholeMap.height) * 1.15;
  final share = (width / _wholeMap.width).clamp(1 / 8, 1.0);
  return Rect.fromCenter(center: bounds.center, width: _wholeMap.width * share, height: _wholeMap.height * share);
}

class _LandingMapState extends State<LandingMap> with TickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final _route = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final _zoom = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  late final _zoomCurve = CurvedAnimation(parent: _zoom, curve: Curves.easeInOutCubic);
  Rect _from = _wholeMap, _to = _wholeMap;
  int? _selected, _hovered;
  bool _started = false;

  bool get _zoomed => _to != _wholeMap;

  /// The part of the map shown right now.
  Rect get _view => Rect.lerp(_from, _to, _zoomCurve.value)!;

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
    _zoomCurve.dispose();
    _zoom.dispose();
    super.dispose();
  }

  /// Jumps to the end for people who turned animations off.
  void _play(AnimationController c) => MediaQuery.disableAnimationsOf(context) ? c.value = 1 : c.forward(from: 0);

  void _select(int? index) {
    if (index == null) return;
    setState(() => _selected = index);
    _play(_route);
    _look(zoomTo(luisianaBarangays[index]));
  }

  /// On the map: a barangay zooms in. The same one again, or outside the barangays, goes back to the whole map.
  void _tap(int? index) => _zoomed && (index == null || index == _selected) ? _showAll() : _select(index);

  /// The chosen barangay stays marked, with its whole way to the town center.
  void _showAll() => _look(_wholeMap);

  void _look(Rect view) {
    setState(() {
      _from = _view;
      _to = view;
    });
    _play(_zoom);
  }

  int? _at(Offset p, Size size) {
    final view = _view;
    final q = view.topLeft + p * (view.width / size.width);
    for (var i = 0; i < luisianaBarangays.length; i++) {
      if (_shapePath(luisianaBarangays[i]).contains(q)) return i;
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
            onTapUp: (e) => _tap(_at(e.localPosition, box.biggest)),
            child: CustomPaint(
              painter: _MapPainter(
                scheme: scheme,
                label: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
                intro: _intro,
                route: _route,
                zoom: _zoom,
                view: () => _view,
                selected: _selected,
                hovered: _hovered,
                townLabel: context.tr('Town center'),
              ),
            ),
          ),
        ),
      ),
    );

    final framed = Stack(
      children: [
        Semantics(
          image: true,
          label: context.tr('Map of the 23 barangays of Luisiana. Use the barangay list below to choose one.'),
          child: map,
        ),
        if (_zoomed)
          Positioned(
            top: 4,
            right: 4,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: scheme.inverseSurface,
                foregroundColor: scheme.onInverseSurface,
                minimumSize: const Size(48, 48),
              ),
              tooltip: context.tr('Show the whole map'),
              onPressed: _showAll,
              icon: const Icon(Icons.zoom_out),
            ),
          ),
      ],
    );

    final choose = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppDropdown<int>(
          key: ValueKey(_selected),
          label: context.tr('Find your barangay'),
          value: _selected,
          items: [for (final (i, b) in luisianaBarangays.indexed) (i, b.name)],
          onChanged: _select,
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Paragraph(
            switch (chosen) {
              null => context.tr('Choose a barangay on the map or in the list.'),
              BarangayShape(inTown: true) => context.tr('{name} is in the town center.', {'name': chosen.name}),
              _ => context.tr('Coming from {name}? Book before you travel to town.', {'name': chosen.name}),
            },
            style: text.bodyLarge,
          ),
        ),
      ],
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('One health unit, 23 barangays'), style: text.headlineLarge),
        const SizedBox(height: 12),
        Paragraph(
          context.tr(
            'Find your barangay and its way to the RHU in the town center. The map here shows places only. '
            'Patient counts are seen only by authorized RHU staff.',
          ),
          style: text.bodyLarge,
        ),
        const SizedBox(height: 24),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: choose),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 900
          ? Row(
              children: [
                Expanded(flex: 5, child: words),
                const SizedBox(width: 48),
                Expanded(
                  flex: 7,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: widget.height ?? 560),
                    // As tall as the map itself, so there is no empty band above and below it.
                    child: Align(heightFactor: 1, child: framed),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [words, const SizedBox(height: 24), framed],
            ),
    );
  }
}

/// The shape in map units.
Path _shapePath(BarangayShape b) {
  final path = Path()..moveTo(b.points[0], b.points[1]);
  for (var i = 2; i < b.points.length; i += 2) {
    path.lineTo(b.points[i], b.points[i + 1]);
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
    required this.zoom,
    required this.view,
    required this.selected,
    required this.hovered,
    required this.townLabel,
  }) : super(repaint: Listenable.merge([intro, route, zoom]));

  final ColorScheme scheme;
  final TextStyle label;
  final Animation<double> intro, route, zoom;

  /// The part of the map to draw.
  final Rect Function() view;
  final int? selected, hovered;
  final String townLabel;

  @override
  void paint(Canvas canvas, Size size) {
    final view = this.view();
    final s = size.width / view.width;
    // Drawn in map units; [px] is a size on the screen, the same at every zoom.
    double px(double v) => v / s;
    Offset toScreen(Offset p) => (p - view.topLeft) * s;
    // The same at every zoom, so a way keeps its shape.
    final inside = 8 * luisianaWidth / size.width;
    final dark = scheme.brightness == Brightness.dark;
    // One colour for every barangay, so the map cannot be read as data.
    final land = dark ? Palette.ink : Palette.sky;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = px(1.5)
      ..color = dark ? Palette.night : Palette.line;

    // Zoomed in, the map is cut to a rounded frame, which fades in with the zoom.
    final frame = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18));
    final closer = ((_wholeMap.width / view.width - 1) / 0.4).clamp(0.0, 1.0);
    canvas.save();
    if (closer > 0) canvas.clipRRect(frame);
    canvas
      ..scale(s)
      ..translate(-view.left, -view.top);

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
      final path = _shapePath(b);
      canvas
        ..drawPath(path, Paint()..color = color.withValues(alpha: t))
        ..drawPath(path, edge);
    }

    // A thin line from every barangay to the town: all of them, one health unit.
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = px(1.6)
      ..color = scheme.onSurface.withValues(alpha: selected == null ? 0.5 : 0.2);
    final reach = Curves.easeInOutCubic.transform(((intro.value - 0.4) / 0.6).clamp(0.0, 1.0));
    if (reach > 0) {
      for (final b in luisianaBarangays.where((b) => !b.inTown)) {
        final metric = _way(Offset(b.x, b.y), _town, inside).computeMetrics().first;
        canvas.drawPath(metric.extractPath(0, metric.length * reach), thin);
        canvas.drawCircle(Offset(b.x, b.y), px(3.5), Paint()..color = scheme.onSurface);
      }
      canvas.drawCircle(_town, px(7 * reach), Paint()..color = scheme.onSurface);
    }

    final home = selected == null ? null : luisianaBarangays[selected!];
    if (home != null) {
      final from = Offset(home.x, home.y), to = _town;
      if (!home.inTown) {
        final metric = _way(from, to, inside).computeMetrics().first;
        final end = metric.length * Curves.easeOutCubic.transform(route.value);
        canvas.drawPath(
          metric.extractPath(0, end),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = px(4)
            ..strokeCap = StrokeCap.round
            ..color = scheme.onSurface,
        );
        final tip = metric.getTangentForOffset(end)!.position;
        canvas.drawCircle(tip, px(7), Paint()..color = scheme.onSurface);
      }
      canvas.drawCircle(
        from,
        px(9 + 6 * (1 - route.value)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = px(3)
          ..color = scheme.onSurface,
      );
    }
    canvas.restore();
    if (closer > 0) {
      canvas.drawRRect(
        frame.deflate(0.75),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = scheme.onSurface.withValues(alpha: 0.35 * closer),
      );
    }

    final named = hovered ?? selected;
    final shown = named == null ? null : luisianaBarangays[named];
    if (shown != null) _pill(canvas, size, shown.name, toScreen(Offset(shown.x, shown.y)));
    if (shown == null && intro.value > 0.9) _pill(canvas, size, townLabel, toScreen(_town));
  }

  /// A gentle curve, kept inside the top edge of the whole map.
  Path _way(Offset from, Offset to, double inside) {
    final top = math.min(from.dy, to.dy) - (from - to).distance * 0.18;
    return Path()
      ..moveTo(from.dx, from.dy)
      ..quadraticBezierTo((from.dx + to.dx) / 2, math.max(inside, top), to.dx, to.dy);
  }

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
    // A name whose middle is outside a zoomed map is kept at its edge.
    final double top = (at.dy - h - 14 < 0 ? at.dy + 14 : at.dy - h - 14).clamp(0.0, math.max(0.0, size.height - h));
    final box = Rect.fromLTWH(left, top, w, h);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(8)), Paint()..color = scheme.inverseSurface);
    tp.paint(canvas, box.topLeft + const Offset(10, 4));
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.scheme != scheme ||
      old.selected != selected ||
      old.hovered != hovered ||
      old.townLabel != townLabel;
}
