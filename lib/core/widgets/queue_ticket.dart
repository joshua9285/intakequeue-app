import 'package:material_ui/material_ui.dart';
import '../i18n/language.dart';

/// The queue ticket: the number on the stub, a dashed line with a notch at both ends, and where to go next.
/// Used by the landing page (a sample number), the patient home and My queue (real data).
class QueueTicket extends StatelessWidget {
  const QueueTicket({
    super.key,
    required this.caption,
    required this.number,
    required this.headline,
    this.subline,
    this.details = const [],
    this.footer,
  });

  /// Small line above the number, e.g. "Sample queue number" or the person's name.
  final String caption;

  /// The queue number, shown very large.
  final String number;

  /// "Go to Vital Signs". Slides in when it changes.
  final String headline;

  /// "Station 1 of 4".
  final String? subline;

  /// Extra rows under the station line (status, people ahead ...). Text on them reads on the ticket colour.
  final List<Widget> details;

  /// A button under everything.
  final Widget? footer;

  /// From this width the number is on the left and the rest on the right.
  static const _wideFrom = 560.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final on = scheme.onInverseSurface;

    final stub = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(context.tr(caption), style: text.bodyLarge?.copyWith(color: on)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            number,
            // The size of the number is already the largest on the page; it does not need to grow with the text.
            textScaler: TextScaler.noScaling,
            style: text.displayLarge?.copyWith(
              fontSize: 112,
              height: 1.1,
              letterSpacing: -2,
              color: on,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
    final rest = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Semantics(
          liveRegion: true,
          child: AnimatedSwitcher(
            duration: Duration(milliseconds: still ? 0 : 220),
            switchInCurve: Curves.easeOutQuart,
            layoutBuilder: (child, old) => Stack(alignment: Alignment.centerLeft, children: [...old, ?child]),
            child: Text(
              context.tr(headline),
              key: ValueKey(headline),
              style: text.headlineSmall?.copyWith(color: on, height: 1.2),
            ),
          ),
        ),
        if (subline != null) ...[
          const SizedBox(height: 4),
          Text(context.tr(subline!), style: text.bodyLarge?.copyWith(color: on)),
        ],
        if (details.isNotEmpty) ...[const SizedBox(height: 16), ...details],
        if (footer != null) ...[const SizedBox(height: 20), footer!],
      ],
    );

    Widget part(Widget child, EdgeInsets padding, _Tear tear) => ClipPath(
      clipper: _TicketPart(tear),
      child: Container(width: double.infinity, color: scheme.inverseSurface, padding: padding, child: child),
    );
    // The ticket colour behind the dashes hides where the two parts meet.
    final tearLine = ColoredBox(
      color: scheme.inverseSurface,
      child: CustomPaint(painter: _TearLine(on.withValues(alpha: .45))),
    );

    return DefaultTextStyle.merge(
      style: TextStyle(color: on),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= _wideFrom) {
            return Stack(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: part(stub, const EdgeInsets.fromLTRB(32, 28, 28, 28), _Tear.right)),
                      Expanded(flex: 6, child: part(rest, const EdgeInsets.fromLTRB(36, 28, 32, 28), _Tear.left)),
                    ],
                  ),
                ),
                Positioned(
                  left: box.maxWidth * 5 / 11 - 1,
                  top: _TicketPart.notch + 8,
                  bottom: _TicketPart.notch + 8,
                  width: 2,
                  child: tearLine,
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              part(stub, const EdgeInsets.fromLTRB(28, 24, 28, 16), _Tear.bottom),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  part(rest, const EdgeInsets.fromLTRB(28, 24, 28, 28), _Tear.top),
                  Positioned(
                    left: _TicketPart.notch + 8,
                    right: _TicketPart.notch + 8,
                    top: -1,
                    height: 2,
                    child: tearLine,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Which edge of this part of the ticket is the torn one.
enum _Tear { top, bottom, left, right }

/// Half of the ticket: rounded outer corners, and a notch at both ends of the torn edge.
class _TicketPart extends CustomClipper<Path> {
  const _TicketPart(this.tear);

  static const notch = 13.0;
  final _Tear tear;

  @override
  Path getClip(Size size) {
    const r = Radius.circular(18);
    Radius corner(bool torn) => torn ? Radius.zero : r;
    final body = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Offset.zero & size,
          topLeft: corner(tear == _Tear.top || tear == _Tear.left),
          topRight: corner(tear == _Tear.top || tear == _Tear.right),
          bottomLeft: corner(tear == _Tear.bottom || tear == _Tear.left),
          bottomRight: corner(tear == _Tear.bottom || tear == _Tear.right),
        ),
      );
    final (a, b) = switch (tear) {
      _Tear.top => (Offset.zero, Offset(size.width, 0)),
      _Tear.bottom => (Offset(0, size.height), Offset(size.width, size.height)),
      _Tear.left => (Offset.zero, Offset(0, size.height)),
      _Tear.right => (Offset(size.width, 0), Offset(size.width, size.height)),
    };
    final holes = Path()
      ..addOval(Rect.fromCircle(center: a, radius: notch))
      ..addOval(Rect.fromCircle(center: b, radius: notch));
    return Path.combine(PathOperation.difference, body, holes);
  }

  @override
  bool shouldReclip(_TicketPart old) => old.tear != tear;
}

/// The dashed line where a ticket would be torn.
class _TearLine extends CustomPainter {
  const _TearLine(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final across = size.width > size.height;
    final length = across ? size.width : size.height;
    for (var at = 0.0; at < length; at += 12) {
      final end = (at + 5).clamp(0.0, length);
      across
          ? canvas.drawLine(Offset(at, 1), Offset(end, 1), paint)
          : canvas.drawLine(Offset(1, at), Offset(1, end), paint);
    }
  }

  @override
  bool shouldRepaint(_TearLine old) => old.color != color;
}

/// One numbered station of the visit, joined to the next by a line.
/// [state] below 0 is done, 0 is now, above 0 is next. Tappable only when [onTap] is given.
class TicketStep extends StatelessWidget {
  const TicketStep({
    super.key,
    required this.number,
    required this.name,
    required this.state,
    required this.last,
    this.detail,
    this.onTap,
  });

  final int number;
  final String name;
  final String? detail;
  final int state;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ms = Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 240);
    final filled = state <= 0;
    return Semantics(
      button: onTap != null,
      selected: state == 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 44,
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      AnimatedContainer(
                        duration: ms,
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: filled ? scheme.primary : scheme.surface,
                          border: Border.all(color: filled ? scheme.primary : scheme.outline, width: 2),
                        ),
                        child: state < 0
                            ? Icon(Icons.check, color: scheme.onPrimary, semanticLabel: context.tr('Done'))
                            : Text(
                                '$number',
                                style: text.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: filled ? scheme.onPrimary : scheme.onSurface,
                                ),
                              ),
                      ),
                      Expanded(
                        child: last
                            ? const SizedBox()
                            : AnimatedContainer(
                                duration: ms,
                                width: 2,
                                color: state < 0 ? scheme.primary : scheme.outlineVariant,
                              ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(state == 0 ? '$name · now' : name),
                          style: state == 0
                              ? text.titleLarge
                              : text.titleMedium?.copyWith(fontWeight: FontWeight.w400),
                        ),
                        if (detail != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            context.tr(detail!),
                            // Body size, not small: older patients read these on the landing page.
                            style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The same station on a line that runs across a wide page. [state] below 0 is done, 0 is now, above 0 is next.
class TicketTrackStep extends StatelessWidget {
  const TicketTrackStep({
    super.key,
    required this.number,
    required this.name,
    this.detail,
    required this.state,
    required this.last,
    this.onTap,
  });

  final int number, state;
  final String name;
  final String? detail;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final filled = state <= 0;
    final ms = Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 240);
    return Semantics(
      button: onTap != null,
      selected: state == 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AnimatedContainer(
                    duration: ms,
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? scheme.primary : scheme.surface,
                      border: Border.all(color: filled ? scheme.primary : scheme.outline, width: 2),
                    ),
                    child: state < 0
                        ? Icon(Icons.check, color: scheme.onPrimary, semanticLabel: context.tr('Done'))
                        : Text(
                            '$number',
                            style: text.titleMedium?.copyWith(color: filled ? scheme.onPrimary : scheme.onSurface),
                          ),
                  ),
                  Expanded(
                    child: last
                        ? const SizedBox()
                        : AnimatedContainer(
                            duration: ms,
                            height: 3,
                            color: state < 0 ? scheme.primary : scheme.outlineVariant,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(state == 0 && onTap == null ? '$name · now' : name),
                      style: state == 0 ? text.titleLarge : text.titleLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 4),
                      Text(context.tr(detail!), style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
