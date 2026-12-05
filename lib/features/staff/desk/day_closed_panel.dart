import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/luisiana_shapes.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/widgets/paragraph.dart';

/// After the day is closed: the result in large numbers, over a night view of Luisiana with a small moon.
/// Always in the dark look of the staff door, in light mode too.
class DayClosedPanel extends StatelessWidget {
  const DayClosedPanel({
    super.key,
    required this.closedAt,
    required this.completed,
    required this.incomplete,
    required this.noShow,
    required this.kept,
  });

  final DateTime closedAt;

  /// Visits completed today; null when the count could not be read.
  final int? completed;
  final int incomplete, noShow, kept;

  @override
  Widget build(BuildContext context) {
    final edge = Theme.of(context).brightness == Brightness.dark;
    return Theme(
      data: AppTheme.dark,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Palette.ink,
          borderRadius: BorderRadius.circular(18),
          border: edge ? Border.all(color: Palette.sky.withValues(alpha: 0.5)) : null,
        ),
        child: CustomPaint(
          painter: const _NightPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 28, 28, 32),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Palette.mist),
              child: Builder(builder: _content),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final results = [
      if (completed != null) _Result('completed', completed!, completed == 1 ? 'visit completed' : 'visits completed'),
      _Result('incomplete', incomplete, '${incomplete == 1 ? 'visit' : 'visits'} marked Incomplete'),
      _Result('noshow', noShow, '${noShow == 1 ? 'booking' : 'bookings'} marked No-show'),
      if (kept > 0) _Result('kept', kept, '${kept == 1 ? 'booking' : 'bookings'} kept to reschedule'),
    ];
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            // Room for the moon.
            padding: const EdgeInsets.only(right: 72),
            child: Wrap(
              spacing: 14,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 24,
                    backgroundColor: Palette.sky,
                    foregroundColor: Palette.night,
                    child: Icon(Icons.check, size: 28),
                  ),
                ),
                Text('Day closed', style: text.displaySmall),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text('${Fmt.date(closedAt)}, ${Fmt.time(closedAt)}', style: text.titleLarge),
          const SizedBox(height: 28),
          LayoutBuilder(
            builder: (context, box) => Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final r in results)
                  // One under the other at the full width on a phone.
                  box.maxWidth < 520 ? SizedBox(width: box.maxWidth, child: r) : r,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One result: a large number over its words.
class _Result extends StatelessWidget {
  const _Result(this.id, this.count, this.label);

  final String id;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      key: ValueKey('result-$id'),
      constraints: const BoxConstraints(minWidth: 180),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
      decoration: BoxDecoration(
        color: Palette.night.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Palette.sky.withValues(alpha: 0.35)),
      ),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$count', style: text.displaySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            Paragraph(label, style: text.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// Luisiana at the right edge and a moon with a few stars, all faint so the text stays readable.
class _NightPainter extends CustomPainter {
  const _NightPainter();

  static const _stars = [(150.0, 46.0, 2.0), (210.0, 92.0, 1.5), (120.0, 118.0, 1.5), (270.0, 40.0, 1.5)];

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width * 0.5 / luisianaWidth, size.height * 1.15 / luisianaHeight);
    final land = Paint()..color = Palette.sky.withValues(alpha: 0.10);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 / scale
      ..color = Palette.sky.withValues(alpha: 0.18);
    canvas
      ..save()
      ..translate(size.width - luisianaWidth * scale * 0.95, size.height - luisianaHeight * scale * 0.82)
      ..scale(scale);
    for (final b in luisianaBarangays) {
      final path = Path()..moveTo(b.points[0], b.points[1]);
      for (var i = 2; i < b.points.length; i += 2) {
        path.lineTo(b.points[i], b.points[i + 1]);
      }
      path.close();
      canvas
        ..drawPath(path, land)
        ..drawPath(path, border);
    }
    canvas.restore();

    // A crescent: a disc with a second disc taken out of it.
    final moon = Offset(size.width - 56, 56);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: moon, radius: 26)),
        Path()..addOval(Rect.fromCircle(center: moon.translate(-12, -8), radius: 24)),
      ),
      Paint()..color = Palette.sky,
    );
    if (size.width < 700) return;
    final star = Paint()..color = Palette.mist.withValues(alpha: 0.45);
    for (final (x, y, r) in _stars) {
      canvas.drawCircle(Offset(size.width - x, y), r, star);
    }
  }

  @override
  bool shouldRepaint(_NightPainter old) => false;
}
