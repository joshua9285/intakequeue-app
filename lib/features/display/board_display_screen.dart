import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import 'display_board.dart';
import 'display_widgets.dart';

/// Public queue display, all stations on one screen (Fig. 15). Owner: Jane Arianne A. Gaela.
/// Layout follows Daniel's display design.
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
        builder: (context, snapshot, status) {
          // A short window, a narrow phone or large text: one scrolling column, so nothing is cut off (WCAG 1.4.4).
          // Filipino sentences are longer, so a narrow phone scrolls too.
          final size = MediaQuery.sizeOf(context);
          final scrolling = MediaQuery.textScalerOf(context).scale(16) > 20 || size.height < 560 || size.width < 480;
          if (scrolling) return _ScrollingBoard(snapshot: snapshot, status: status);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DisplayHeader(title: context.tr('RHU Luisiana: Now serving'), status: status),
              const SizedBox(height: 16),
              NoticeBanner(snapshot.noticesFor()),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, size) {
                    if (snapshot.boards.isEmpty) {
                      return Center(child: Text(context.tr('No stations are set up yet.'), style: text.headlineSmall));
                    }
                    // Wide screen (a TV): every station side by side. Medium window: a 2-column grid that
                    // still fits all stations without scrolling. Phone: one scrolling column.
                    final columns = size.maxWidth >= 900 ? snapshot.boards.length : (size.maxWidth >= 560 ? 2 : 1);
                    final rows = (snapshot.boards.length / columns).ceil();
                    final fits = columns > 1 && size.maxHeight / rows >= 200;
                    final big = size.maxWidth >= 900;
                    Widget card(DisplayBoard b) => _StationCard(board: b, tall: fits, big: big);
                    if (!fits) {
                      return ListView.separated(
                        itemCount: snapshot.boards.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) => card(snapshot.boards[i]),
                      );
                    }
                    return Column(
                      children: [
                        for (var r = 0; r < rows; r++) ...[
                          if (r > 0) const SizedBox(height: 16),
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var c = 0; c < columns; c++) ...[
                                  if (c > 0) const SizedBox(width: 16),
                                  Expanded(
                                    child: r * columns + c < snapshot.boards.length
                                        ? card(snapshot.boards[r * columns + c])
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              _Footer(stations: snapshot.boards),
            ],
          );
        },
      ),
    );
  }
}

/// The board as one scrolling column: header, notices, one card per station, footer.
class _ScrollingBoard extends StatelessWidget {
  const _ScrollingBoard({required this.snapshot, required this.status});

  final DisplaySnapshot snapshot;
  final LiveStatus status;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      DisplayHeader(title: context.tr('RHU Luisiana: Now serving'), status: status),
      const SizedBox(height: 16),
      NoticeBanner(snapshot.noticesFor()),
      if (snapshot.boards.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(context.tr('No stations are set up yet.'), style: Theme.of(context).textTheme.headlineSmall),
        ),
      for (final b in snapshot.boards) ...[_StationCard(board: b, tall: false), const SizedBox(height: 12)],
      _Footer(stations: snapshot.boards),
    ],
  );
}

class _StationCard extends StatelessWidget {
  const _StationCard({required this.board, required this.tall, this.big = false});

  final DisplayBoard board;

  /// True when the card fills the height it is given (TV or grid).
  final bool tall;

  /// True on a TV, where the number can be very large.
  final bool big;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    // Grid on a medium window: less text around the number so the number stays big.
    final compact = tall && !big;
    // The number being called; when none is, the one being served, as on the first page's live box.
    final calling = board.calling.firstOrNull;
    final current = calling ?? board.inService.firstOrNull;
    final serving = calling == null && current != null;
    final next = board.next.take(3).toList();
    final more = board.waitingCount - next.length;

    // On a TV or grid every card keeps the same room for the name and for the next numbers,
    // so the big numbers line up across the screen even when one station name takes two lines.
    Widget lines(int count, TextStyle? style, Widget child) {
      if (!tall) return child;
      final height = MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 16) * 1.25 * count;
      return SizedBox(height: height, child: Center(child: child));
    }

    final nameStyle = text.headlineSmall?.copyWith(fontWeight: FontWeight.w800);
    final nextStyle = text.headlineSmall?.copyWith(fontWeight: FontWeight.w700);
    final moreStyle = text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

    final number = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        current?.label ?? '—',
        style: text.displayLarge?.copyWith(color: Theme.of(context).colorScheme.onSurface, fontSize: big ? 120 : 80),
      ),
    );

    return FlashOnChange(
      // Flash only for a new call, not when a called number moves on to being served.
      value: calling?.label,
      builder: (context, flash) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        padding: EdgeInsets.all(compact ? 12 : 20),
        decoration: displayPanel(flash: flash, flashColor: colors.called, ink: Theme.of(context).colorScheme.onSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            lines(
              2,
              nameStyle,
              Text(
                board.stationName,
                textAlign: TextAlign.center,
                maxLines: tall ? 2 : null,
                overflow: tall ? TextOverflow.ellipsis : null,
                style: nameStyle,
              ),
            ),
            if (!compact) ...[
              const SizedBox(height: 8),
              Text(
                context.tr(serving ? 'In service' : 'Now serving'),
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(
                  color: serving ? colors.inService : colors.called,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (tall) Expanded(child: Center(child: number)) else Center(child: number),
            // The grid has no line above the number, so it says "In service" here instead.
            if (compact && serving) Center(child: DisplayBadge('In service', colors.inService.withValues(alpha: .5))),
            if (current?.isPriority ?? false)
              Center(child: DisplayBadge('Priority', colors.priority.withValues(alpha: .5))),
            if (board.isPaused) ...[
              const SizedBox(height: 8),
              Center(child: DisplayBadge('Paused', colors.called.withValues(alpha: .6))),
            ],
            SizedBox(height: compact ? 4 : 12),
            if (compact)
              Text(
                next.isEmpty
                    ? context.tr('No one waiting')
                    : '${context.tr('Next')}: ${next.map((n) => n.isPriority ? '${n.label} (P)' : n.label).join('  ')}${more > 0 ? '  +$more' : ''}',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              )
            else ...[
              Text(
                context.tr('Next'),
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(color: colors.waiting),
              ),
              lines(
                2,
                nextStyle,
                Text(
                  next.isEmpty
                      ? context.tr('No one waiting')
                      : next.map((n) => n.isPriority ? '${n.label} (P)' : n.label).join('   '),
                  textAlign: TextAlign.center,
                  maxLines: tall ? 2 : null,
                  style: nextStyle,
                ),
              ),
              if (more > 0)
                Text(context.tr('+ {more} more', {'more': more}), textAlign: TextAlign.center, style: moreStyle)
              else if (tall)
                // The same room as the line above, so the cards stay level.
                lines(1, moreStyle, const SizedBox.shrink()),
            ],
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final note = Text(
      context.tr('Queue numbers only. Names are never shown. (P) = priority lane.'),
      style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 16),
    );
    final quiet = TextButton.styleFrom(foregroundColor: scheme.onSurfaceVariant);
    // For whoever set up the screen: small and at the edge, but still buttons that look like buttons.
    final buttons = Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        PopupMenuButton<String>(
          tooltip: context.tr('Show one station on this screen'),
          onSelected: (id) => context.go(Routes.displayFor(id)),
          itemBuilder: (_) => [
            for (final s in stations) PopupMenuItem(value: s.stationId, child: Text(s.stationName)),
          ],
          child: IgnorePointer(
            child: TextButton.icon(
              style: quiet,
              onPressed: () {},
              icon: const Icon(Icons.tv_outlined),
              label: Text(context.tr('One station')),
            ),
          ),
        ),
        TextButton.icon(
          style: quiet,
          onPressed: () => context.go(Routes.landing),
          icon: const Icon(Icons.close),
          label: Text(context.tr('Exit display')),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, size) => size.maxWidth >= 700
          ? Row(
              children: [
                Expanded(child: note),
                const SizedBox(width: 16),
                buttons,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [note, const SizedBox(height: 4), buttons],
            ),
    );
  }
}
