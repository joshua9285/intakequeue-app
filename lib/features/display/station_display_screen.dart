import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import 'display_board.dart';
import 'display_widgets.dart';

/// Public queue display for ONE station (Fig. 15): for a TV beside a station's room.
/// Owner: Jane Arianne A. Gaela. The main display is BoardDisplayScreen (all stations).
///
/// Queue numbers only, never names. No login and no buttons; long-press the station name to go back
/// to the all-stations board.
class StationDisplayScreen extends StatelessWidget {
  const StationDisplayScreen({super.key, required this.stationId, required this.source});

  final String stationId;
  final DisplaySource source;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: LiveDisplay(
        source: source,
        builder: (context, snapshot, status) {
          final board = snapshot.board(stationId);
          if (board == null) return _UnknownStation(stationId: stationId);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TopBar(stationName: board.stationName, status: status),
              const SizedBox(height: 16),
              NoticeBanner([
                if (board.isPaused) 'This station is paused for a short while. Please stay in the waiting area.',
                ...snapshot.noticesFor(stationId),
              ]),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, size) {
                    final calling = _CallingPanel(board: board);
                    final next = _NextPanel(board: board);
                    // A TV is wide: side by side. A phone or narrow window: one above the other.
                    return size.maxWidth >= 760
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 3, child: calling),
                              const SizedBox(width: 20),
                              Expanded(flex: 2, child: next),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 3, child: calling),
                              const SizedBox(height: 16),
                              Expanded(flex: 4, child: next),
                            ],
                          );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('Please wait for your number. Keep your queue slip with you.'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.stationName, required this.status});

  final String stationName;
  final LiveStatus status;

  @override
  Widget build(BuildContext context) => DisplayHeader(
    title: stationName,
    status: status,
    // Hidden way back to the all-stations board for whoever sets up the TV.
    onLongPressTitle: () => context.go(Routes.display),
  );
}

class _UnknownStation extends StatelessWidget {
  const _UnknownStation({required this.stationId});

  final String stationId;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(context.tr('Station {stationId} is not on the queue board.', {'stationId': stationId}), style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        TextButton(onPressed: () => context.go(Routes.display), child: Text(context.tr('Show all stations'))),
      ],
    ),
  );
}

class _CallingPanel extends StatelessWidget {
  const _CallingPanel({required this.board});

  final DisplayBoard board;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final current = board.calling.firstOrNull;
    final alsoCalling = board.calling.skip(1).toList();

    return FlashOnChange(
      value: current?.label,
      builder: (context, flash) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 700 ? 20 : 28),
        decoration: displayPanel(flash: flash, flashColor: colors.called, ink: Theme.of(context).colorScheme.onSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Now calling'),
              style: text.headlineMedium?.copyWith(color: colors.called, fontWeight: FontWeight.w700),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                    child: Column(
                      key: ValueKey(current?.label),
                      children: [
                        Text(
                          current?.label ?? '—',
                          style: text.displayLarge?.copyWith(
                            fontSize: 200,
                            color: Theme.of(context).colorScheme.onSurface,
                            letterSpacing: 4,
                          ),
                        ),
                        if (current?.isPriority ?? false)
                          DisplayBadge('Priority', colors.priority.withValues(alpha: .5)),
                        if (current == null)
                          Text(
                            context.tr('No number called yet'),
                            style: text.headlineSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (alsoCalling.isNotEmpty) _NumberLine(label: context.tr('Also called'), numbers: alsoCalling, color: colors.called),
            if (board.inService.isNotEmpty) ...[
              const SizedBox(height: 8),
              _NumberLine(label: context.tr('In service'), numbers: board.inService, color: colors.inService),
            ],
          ],
        ),
      ),
    );
  }
}

/// "In service  A-010  A-011" on one line, wrapping on small screens.
class _NumberLine extends StatelessWidget {
  const _NumberLine({required this.label, required this.numbers, required this.color});

  final String label;
  final List<BoardNumber> numbers;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall;
    return Wrap(
      spacing: 20,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          context.tr(label),
          style: style?.copyWith(color: color, fontWeight: FontWeight.w700),
        ),
        for (final n in numbers) Text(n.label, style: style?.copyWith(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _NextPanel extends StatelessWidget {
  const _NextPanel({required this.board});

  final DisplayBoard board;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final more = board.waitingCount - board.next.length;

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: displayPanel(flash: false, flashColor: colors.called, ink: Theme.of(context).colorScheme.onSurface),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Next'),
            style: text.headlineMedium?.copyWith(color: colors.waiting, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          if (board.next.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  context.tr('No one waiting'),
                  style: text.headlineSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                children: [
                  for (final n in board.next)
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              alignment: Alignment.centerLeft,
                              fit: BoxFit.scaleDown,
                              child: Text(
                                n.label,
                                style: text.displayMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface),
                              ),
                            ),
                          ),
                          if (n.isPriority) DisplayBadge('Priority', colors.priority.withValues(alpha: .5)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (more > 0)
            Text(
              context.tr('+ {more} more waiting', {'more': more}),
              style: text.titleLarge?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}
