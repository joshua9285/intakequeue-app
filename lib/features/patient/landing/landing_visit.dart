import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../core/widgets/queue_ticket.dart';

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
        Text(context.tr('One number for the whole visit'), style: text.headlineLarge),
        const SizedBox(height: 12),
        Text(
          context.tr('You keep the same queue number from station to station. Choose a station to see the ticket move. '
          'Your stations may differ by service.'),
          textAlign: TextAlign.justify,
          style: text.bodyLarge,
        ),
      ],
    );
    final last = _at == _stations.length - 1;
    final ticket = QueueTicket(
      caption: 'Sample queue number',
      number: '014',
      headline: 'Go to ${_stations[_at].$1}',
      subline: 'Station ${_at + 1} of ${_stations.length}',
      footer: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.onInverseSurface,
          side: BorderSide(color: Theme.of(context).colorScheme.onInverseSurface),
        ),
        onPressed: () => setState(() => _at = (_at + 1) % _stations.length),
        icon: Icon(last ? Icons.replay : Icons.arrow_forward),
        label: Text(last ? context.tr('Start again') : context.tr('Next station')),
      ),
    );
    final steps = Column(
      children: [
        for (final (i, s) in _stations.indexed)
          TicketStep(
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
