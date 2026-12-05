import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import '../../core/widgets/display_settings.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import 'chime.dart';
import 'display_board.dart';
import 'display_widgets.dart';

/// Public queue display, all stations on one screen (Fig. 15). Owner: Jane Arianne A. Gaela.
/// Layout follows Daniel's display design.
///
/// The waiting-area TV: each station's number now serving and the next numbers. Queue numbers only,
/// never names. No login. For a TV at one station, use "One station" (StationDisplayScreen).
///
/// A chime on a new number once "Turn on sound" is tapped (DisplayChime).
class BoardDisplayScreen extends StatelessWidget {
  const BoardDisplayScreen({super.key, required this.source});

  final DisplaySource source;

  /// A TV or computer screen, where the stations sit side by side: the board fills the screen with no menu
  /// bar. On a phone (a patient checking the board) the site's bar stays, to find the way back.
  static bool fullScreen(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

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
              DisplayHeader(title: context.tr('RHU Luisiana queue'), status: status),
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
      DisplayHeader(title: context.tr('RHU Luisiana queue'), status: status),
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

  /// True on a TV, where the numbers can be very large.
  final bool big;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => _card(context, box.maxWidth));

  Widget _card(BuildContext context, double width) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final ink = Theme.of(context).colorScheme.onSurface;
    // Grid on a medium window: less text around the number so the number stays big.
    final compact = tall && !big;
    // The number being called; when none is, the one being served, as on the first page's live box.
    final calling = board.calling.firstOrNull;
    final current = calling ?? board.inService.firstOrNull;
    final serving = calling == null && current != null;
    final next = board.next.take(3).toList();
    final more = board.waitingCount - next.length;

    // On a TV the next numbers grow with the card: people look for their own number there, from across the room.
    final nextSize = big ? (width / 10).clamp(28.0, 48.0) : (text.headlineSmall?.fontSize ?? 24);
    final nameStyle = text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, fontSize: big ? 30 : null);
    final nextStyle = text.headlineSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: nextSize, color: ink);
    final moreStyle = text.titleMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final labelStyle = text.titleLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: big ? 26 : null);

    // On a TV or grid every card keeps the same room for the name and for the next numbers,
    // so the big numbers line up across the screen even when one station name takes two lines.
    Widget lines(int count, TextStyle? style, Widget child) {
      if (!tall) return child;
      final height = MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 16) * 1.3 * count;
      return SizedBox(height: height, child: Center(child: child));
    }

    final numberText = Text(
      current?.label ?? '—',
      style: text.displayLarge?.copyWith(color: ink, fontSize: big ? 200 : 80),
    );
    // On a TV or grid the number grows to fill its card; a dash for "nothing yet" stays its own size.
    final number = tall && current != null
        ? FractionallySizedBox(widthFactor: .92, heightFactor: .85, child: FittedBox(child: numberText))
        : FittedBox(fit: BoxFit.scaleDown, child: numberText);

    return FlashOnChange(
      // Flash (and chime) only for a new call, not when a called number moves on to being served.
      value: calling?.label,
      builder: (context, flash) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        padding: EdgeInsets.all(compact ? 12 : 20),
        decoration: displayPanel(flash: flash, flashColor: colors.called, ink: ink),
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
                context.tr(serving ? 'In service' : 'Now calling'),
                textAlign: TextAlign.center,
                style: labelStyle?.copyWith(color: serving ? colors.inService : colors.called),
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
              next.isEmpty
                  ? Text(
                      context.tr('No one waiting'),
                      textAlign: TextAlign.center,
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    )
                  : _NextNumbers(
                      next,
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: ink),
                      lead: '${context.tr('Next')}: ',
                      more: more,
                      maxLines: 1,
                    )
            else ...[
              Text(
                context.tr('Next'),
                textAlign: TextAlign.center,
                style: labelStyle?.copyWith(color: colors.waiting, fontWeight: FontWeight.w600),
              ),
              lines(
                2,
                nextStyle,
                next.isEmpty
                    ? Text(context.tr('No one waiting'), textAlign: TextAlign.center, style: nextStyle)
                    : _NextNumbers(next, style: nextStyle, maxLines: tall ? 2 : null),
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

/// The waiting numbers in a line, a small purple "P" beside each one in the priority lane.
class _NextNumbers extends StatelessWidget {
  const _NextNumbers(this.numbers, {required this.style, this.lead, this.more = 0, this.maxLines});

  final List<BoardNumber> numbers;
  final TextStyle? style;

  /// Words before the numbers, such as "Next: ".
  final String? lead;

  /// Numbers not shown, added as "+3" at the end.
  final int more;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final size = style?.fontSize ?? 24;
    return Text.rich(
      TextSpan(
        children: [
          if (lead != null) TextSpan(text: lead),
          for (final (i, n) in numbers.indexed) ...[
            if (i > 0) const TextSpan(text: '   '),
            TextSpan(text: n.label),
            if (n.isPriority)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: EdgeInsets.only(left: size * .2),
                  child: PriorityMark(size: size),
                ),
              ),
          ],
          if (more > 0) TextSpan(text: '   +$more'),
        ],
      ),
      textAlign: TextAlign.center,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style,
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.stations});

  final List<DisplayBoard> stations;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final noteStyle = TextStyle(color: scheme.onSurfaceVariant, fontSize: 16);
    final note = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${context.tr('Queue numbers only. Names are never shown.')}  '),
          const WidgetSpan(alignment: PlaceholderAlignment.middle, child: PriorityMark(size: 16)),
          TextSpan(text: ' ${context.tr('= priority lane')}'),
        ],
      ),
      style: noteStyle,
    );
    // On a phone (a patient checking the board) the site's bar is there: Home leaves the page, and the screen setup
    // below is for the waiting-area TV only. So the phone shows the note alone.
    if (!BoardDisplayScreen.fullScreen(context)) return note;
    final quiet = TextButton.styleFrom(foregroundColor: scheme.onSurfaceVariant);
    // For whoever set up the TV: small and at the edge, but still buttons that look like buttons.
    // There is no menu bar on a TV, so the display settings (language, text size, light or dark) are here.
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DisplaySettingsButton(foregroundColor: scheme.onSurfaceVariant),
        const ChimeButton(),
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
      builder: (context, size) => size.maxWidth >= 1000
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
