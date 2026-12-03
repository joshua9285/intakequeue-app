import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';
import '../../app/theme.dart';
import '../constants.dart';

/// IntakeQueue logo: a queue ticket (the two side notches) with a health cross and three patients in line.
/// The same drawing is in assets/logo/intakequeue-mark.svg.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 38});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(dark: Theme.of(context).brightness == Brightness.dark),
    ),
  );
}

/// The mark with the name. Shrinks instead of overflowing.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.suffix});

  /// Which site this is, for example "Patient".
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 23, height: 1);
    return Semantics(
      label: suffix == null ? AppText.appName : '${AppText.appName}, $suffix',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LogoMark(),
            const SizedBox(width: 11),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Intake'),
                  TextSpan(
                    text: 'Queue',
                    style: TextStyle(color: scheme.secondary),
                  ),
                ],
              ),
              style: name,
            ),
            if (suffix != null) ...[
              const SizedBox(width: 12),
              SizedBox(height: 22, child: VerticalDivider(width: 1, color: scheme.outline)),
              const SizedBox(width: 12),
              Text(context.tr(suffix!), style: Theme.of(context).textTheme.bodyLarge),
            ],
          ],
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final tile = Path()
      ..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 100, 100), const Radius.circular(25)));
    final notches = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, 67), radius: 6.5))
      ..addOval(Rect.fromCircle(center: const Offset(100, 67), radius: 6.5));
    canvas.drawPath(
      Path.combine(PathOperation.difference, tile, notches),
      Paint()..color = dark ? Palette.sky : Palette.ink,
    );
    final mark = dark ? Palette.night : Palette.sky;
    final cross = Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(41.5, 14, 17, 48), const Radius.circular(4.5))),
      Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(26, 29.5, 48, 17), const Radius.circular(4.5))),
    );
    canvas.drawPath(cross, Paint()..color = mark);
    for (final (x, opacity) in [(30.0, 1.0), (50.0, 0.7), (70.0, 0.4)]) {
      canvas.drawCircle(Offset(x, 80), 6, Paint()..color = mark.withValues(alpha: opacity));
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.dark != dark;
}
