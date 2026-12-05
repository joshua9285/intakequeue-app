import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../core/widgets/queue_ticket.dart';
import '../../../core/widgets/paragraph.dart';

const _stations = [
  ('Vital Signs', 'Your blood pressure, temperature and other vital signs are checked.'),
  ('PhilHealth and assessment', 'PhilHealth check, health assessment and photo consent.'),
  ('Consultation', 'You talk with a health professional.'),
  ('Pharmacy', 'Last stop before you go home.'),
];

/// Shows how one queue number is kept from station to station: the ticket follows the stations, the number on it
/// stays the same. The number is a sample.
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
    // Four stations side by side need room; larger words need more of it.
    final wide = MediaQuery.sizeOf(context).width >= 1100 * MediaQuery.textScalerOf(context).scale(16) / 16;
    final last = _at == _stations.length - 1;

    final intro = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('One number for the whole visit'), style: text.headlineLarge),
          const SizedBox(height: 12),
          Paragraph(
            context.tr(
              'You keep the same queue number from station to station. Choose a station to see the ticket move. '
              'Your stations may differ by service.',
            ),
            style: text.bodyLarge,
          ),
        ],
      ),
    );
    // Outlined, not filled: this only moves the sample ticket. "Patient log in" stays the one filled button.
    final button = OutlinedButton.icon(
      onPressed: () => setState(() => _at = (_at + 1) % _stations.length),
      icon: Icon(last ? Icons.replay : Icons.arrow_forward),
      label: Text(last ? context.tr('Start again') : context.tr('Next station')),
    );
    final ticket = QueueTicket(
      caption: 'Sample queue number',
      number: '014',
      headline: 'Go to ${_stations[_at].$1}',
      subline: 'Station ${_at + 1} of ${_stations.length}',
    );

    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          intro,
          const SizedBox(height: 28),
          ticket,
          const SizedBox(height: 16),
          button,
          const SizedBox(height: 20),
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
    }
    // Wide: two equal halves, like the hero above. The words, the ticket and its button sit against the left
    // edge; the four stations sit against the right edge, so the section is balanced on a wide screen.
    // Choosing a station changes the ticket and marks the station.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  intro,
                  const SizedBox(height: 28),
                  ticket,
                  const SizedBox(height: 16),
                  button,
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 56),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
              ),
            ),
          ),
        ),
      ],
    );
  }
}
