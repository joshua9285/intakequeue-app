import 'package:material_ui/material_ui.dart';
import '../i18n/language.dart';

/// The queue ticket: a rounded card with a notch on each side, a very large queue number and
/// where to go next. Used by the landing page (a sample number) and by My queue (real data).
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final still = MediaQuery.disableAnimationsOf(context);
    return ClipPath(
      clipper: const _TicketClipper(),
      child: Container(
        width: double.infinity,
        color: scheme.inverseSurface,
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 24),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: scheme.onInverseSurface),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr(caption), style: text.bodyMedium?.copyWith(color: scheme.onInverseSurface)),
              FittedBox(
                child: Text(
                  number,
                  style: text.displayLarge?.copyWith(fontSize: 128, height: 1.05, color: scheme.onInverseSurface),
                ),
              ),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: still ? 0 : 260),
                  switchInCurve: Curves.easeOutQuart,
                  layoutBuilder: (child, old) => Stack(alignment: Alignment.centerLeft, children: [...old, ?child]),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a),
                      child: child,
                    ),
                  ),
                  child: Text(
                    context.tr(headline),
                    key: ValueKey(headline),
                    style: text.headlineSmall?.copyWith(color: scheme.onInverseSurface),
                  ),
                ),
              ),
              if (subline != null) Text(context.tr(subline!), style: text.bodyMedium?.copyWith(color: scheme.onInverseSurface)),
              if (details.isNotEmpty) ...[const SizedBox(height: 16), ...details],
              if (footer != null) ...[const SizedBox(height: 20), footer!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded ticket with a notch on each side.
class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();

  @override
  Path getClip(Size size) {
    final body = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18)));
    final y = size.height * 0.56;
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, y), radius: 14))
      ..addOval(Rect.fromCircle(center: Offset(size.width, y), radius: 14));
    return Path.combine(PathOperation.difference, body, holes);
  }

  @override
  bool shouldReclip(_TicketClipper old) => false;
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
                          style: text.titleLarge?.copyWith(fontWeight: state == 0 ? FontWeight.w700 : FontWeight.w400),
                        ),
                        if (detail != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            context.tr(detail!),
                            textAlign: TextAlign.justify,
                            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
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
