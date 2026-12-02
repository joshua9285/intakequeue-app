import 'package:material_ui/material_ui.dart';

const _stations = [
  ('Vital Signs', 'Your blood pressure, temperature and other vital signs are checked.'),
  ('PhilHealth and assessment', 'PhilHealth check, health assessment and photo consent.'),
  ('Consultation', 'You talk with a health professional.'),
  ('Pharmacy', 'Last stop before you go home.'),
];

/// Shows how one queue number is kept from station to station. The number is a sample.
class LandingVisit extends StatefulWidget {
  const LandingVisit({super.key});

  @override
  State<LandingVisit> createState() => _LandingVisitState();
}

class _LandingVisitState extends State<LandingVisit> {
  int _at = 0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final intro = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('One number for the whole visit', style: text.headlineLarge),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            'You keep the same queue number from station to station. Choose a station to see the ticket move. '
            'Your stations may differ by service.',
            textAlign: TextAlign.justify,
            style: text.bodyLarge,
          ),
        ),
      ],
    );
    final ticket = _Ticket(at: _at, onNext: () => setState(() => _at = (_at + 1) % _stations.length));
    final steps = Column(
      children: [
        for (final (i, s) in _stations.indexed)
          _Station(
            number: i + 1,
            name: s.$1,
            detail: s.$2,
            state: i.compareTo(_at),
            last: i == _stations.length - 1,
            onTap: () => setState(() => _at = i),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        intro,
        const SizedBox(height: 32),
        if (wide)
          Row(
            children: [
              Expanded(flex: 4, child: ticket),
              const SizedBox(width: 64),
              Expanded(flex: 6, child: steps),
            ],
          )
        else ...[
          ticket,
          const SizedBox(height: 24),
          steps,
        ],
      ],
    );
  }
}

class _Ticket extends StatelessWidget {
  const _Ticket({required this.at, required this.onNext});

  final int at;
  final VoidCallback onNext;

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
              Text('Sample queue number', style: text.bodyMedium?.copyWith(color: scheme.onInverseSurface)),
              FittedBox(
                child: Text(
                  '014',
                  style: text.displayLarge?.copyWith(fontSize: 128, height: 1.05, color: scheme.onInverseSurface),
                ),
              ),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: still ? 0 : 260),
                  switchInCurve: Curves.easeOutQuart,
                  layoutBuilder: (child, old) =>
                      Stack(alignment: Alignment.centerLeft, children: [...old, ?child]),
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a),
                      child: child,
                    ),
                  ),
                  child: Text(
                    'Go to ${_stations[at].$1}',
                    key: ValueKey(at),
                    style: text.headlineSmall?.copyWith(color: scheme.onInverseSurface),
                  ),
                ),
              ),
              Text(
                'Station ${at + 1} of ${_stations.length}',
                style: text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.onInverseSurface,
                  side: BorderSide(color: scheme.onInverseSurface),
                ),
                onPressed: onNext,
                icon: Icon(at == _stations.length - 1 ? Icons.replay : Icons.arrow_forward),
                label: Text(at == _stations.length - 1 ? 'Start again' : 'Next station'),
              ),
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

class _Station extends StatelessWidget {
  const _Station({
    required this.number,
    required this.name,
    required this.detail,
    required this.state,
    required this.last,
    required this.onTap,
  });

  final int number;
  final String name, detail;

  /// Below 0 is done, 0 is now, above 0 is next.
  final int state;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ms = Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 240);
    final filled = state <= 0;
    return Semantics(
      button: true,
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
                            ? Icon(Icons.check, color: scheme.onPrimary, semanticLabel: 'Done')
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
                          state == 0 ? '$name · now' : name,
                          style: text.titleLarge?.copyWith(
                            fontWeight: state == 0 ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(detail, textAlign: TextAlign.justify, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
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
