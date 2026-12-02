import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import 'display_board.dart';
import 'display_widgets.dart';

/// Public queue display, all stations on one screen (Fig. 15). Owner: Jane Arianne A. Gaela.
/// Layout follows Alexander's design in lib/preview (DisplayPage).
///
/// The waiting-area TV: each station's number now serving and the next numbers. Queue numbers only,
/// never names. No login. For a TV at one station, use "One station" (StationDisplayScreen).
///
/// Still to do: J10 plugs in the live source (Daniel's D6); a chime on a new number (needs a sound file).
class BoardDisplayScreen extends StatelessWidget {
  const BoardDisplayScreen({super.key, required this.source});

  final DisplaySource source;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: LiveDisplay(
        source: source,
        builder: (context, snapshot, status) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DisplayHeader(title: 'RHU Luisiana: Now serving', status: status),
            const SizedBox(height: 16),
            NoticeBanner(snapshot.noticesFor()),
            Expanded(
              child: LayoutBuilder(
                builder: (context, size) {
                  final cards = [for (final b in snapshot.boards) _StationCard(board: b, tall: size.maxWidth >= 900)];
                  if (cards.isEmpty) {
                    return Center(child: Text('No stations are set up yet.', style: text.headlineSmall));
                  }
                  // A TV: the stations side by side, filling the screen. Smaller screens: a scrolling list.
                  return size.maxWidth >= 900
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, c) in cards.indexed) ...[
                              if (i > 0) const SizedBox(width: 16),
                              Expanded(child: c),
                            ],
                          ],
                        )
                      : ListView.separated(
                          itemCount: cards.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 12),
                          itemBuilder: (_, i) => cards[i],
                        );
                },
              ),
            ),
            const SizedBox(height: 12),
            _Footer(stations: snapshot.boards),
          ],
        ),
      ),
    );
  }
}

class _StationCard extends StatelessWidget {
  const _StationCard({required this.board, required this.tall});

  final DisplayBoard board;

  /// True on a TV, where the card fills the screen height.
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final current = board.calling.firstOrNull;
    final next = board.next.take(3).toList();
    final more = board.waitingCount - next.length;

    final number = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        current?.label ?? '—',
        style: text.displayLarge?.copyWith(color: Colors.white, fontSize: tall ? 120 : 80),
      ),
    );

    return FlashOnChange(
      value: current?.label,
      builder: (context, flash) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        padding: const EdgeInsets.all(20),
        decoration: displayPanel(flash: flash, flashColor: colors.called),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              board.stationName,
              textAlign: TextAlign.center,
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Now serving',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(color: colors.called, fontWeight: FontWeight.w700),
            ),
            if (tall) Expanded(child: Center(child: number)) else Center(child: number),
            if (current?.isPriority ?? false)
              Center(child: DisplayBadge('Priority', colors.priority.withValues(alpha: .5))),
            if (board.isPaused) ...[
              const SizedBox(height: 8),
              Center(child: DisplayBadge('Paused', colors.called.withValues(alpha: .6))),
            ],
            const SizedBox(height: 12),
            Text(
              'Next',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(color: colors.waiting),
            ),
            Text(
              next.isEmpty ? 'No one waiting' : next.map((n) => n.isPriority ? '${n.label} (P)' : n.label).join('   '),
              textAlign: TextAlign.center,
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (more > 0)
              Text(
                '+ $more more',
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(color: Colors.white70),
              ),
          ],
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.stations});

  final List<DisplayBoard> stations;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 16,
    children: [
      const Text(
        'Queue numbers only. Names are never shown. (P) = priority lane.',
        style: TextStyle(color: Colors.white70, fontSize: 16),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<String>(
            tooltip: 'Show one station on this screen',
            onSelected: (id) => context.go(Routes.displayFor(id)),
            itemBuilder: (_) => [
              for (final s in stations) PopupMenuItem(value: s.stationId, child: Text(s.stationName)),
            ],
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Text('One station', style: TextStyle(color: Colors.white70)),
            ),
          ),
          TextButton(
            onPressed: () => context.go(Routes.landing),
            child: const Text('Exit display', style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    ],
  );
}
