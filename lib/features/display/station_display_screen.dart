import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/widgets/display_settings.dart';
import 'board_display_screen.dart';
import 'chime.dart';
import 'display_board.dart';
import 'display_widgets.dart';

/// Public queue display for ONE station (Fig. 15): for a TV beside a station's room.
/// Owner: Jane Arianne A. Gaela. The main display is BoardDisplayScreen (all stations).
///
/// Queue numbers only, never names. No login. On a TV the footer has small buttons for whoever sets it up:
/// display settings, the chime, and back to the all-stations board. On a phone the site's bar is the way back.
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
          final top = [
            _TopBar(stationName: board.stationName, status: status),
            const SizedBox(height: 16),
            NoticeBanner([
              if (board.isPaused) 'This station is paused for a short while. Please stay in the waiting area.',
              ...snapshot.noticesFor(stationId),
            ]),
          ];
          // Small buttons for whoever sets up the TV. On a phone the site's bar has the settings and the way back.
          final quiet = Theme.of(context).colorScheme.onSurfaceVariant;
          final onTv = BoardDisplayScreen.fullScreen(context);
          final footer = Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            children: [
              Text(
                context.tr('Please wait for your number. Keep your queue slip with you.'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: quiet),
              ),
              if (onTv) DisplaySettingsButton(foregroundColor: quiet),
              const ChimeButton(),
              if (onTv)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: quiet),
                  onPressed: () => context.go(Routes.display),
                  icon: const Icon(Icons.arrow_back),
                  label: Text(context.tr('Show all stations')),
                ),
            ],
          );
          return LayoutBuilder(
            builder: (context, size) {
              // A TV is wide: the two panels side by side, filling the screen.
              if (size.maxWidth >= 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...top,
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 3, child: _CallingPanel(board: board)),
                          const SizedBox(width: 20),
                          Expanded(flex: 2, child: _NextPanel(board: board)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    footer,
                  ],
                );
              }
              // A phone or narrow window: everything one above the other at its own height, and the whole
              // page scrolls, so nothing is squeezed or cut off, even with large text.
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...top,
                    _CallingPanel(board: board, compact: true),
                    const SizedBox(height: 16),
                    _NextPanel(board: board, compact: true),
                    const SizedBox(height: 16),
                    footer,
                  ],
                ),
              );
            },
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
  Widget build(BuildContext context) => DisplayHeader(title: stationName, status: status);
}

class _UnknownStation extends StatelessWidget {
  const _UnknownStation({required this.stationId});

  final String stationId;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.tr('Station {stationId} is not on the queue board.', {'stationId': stationId}),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        TextButton(onPressed: () => context.go(Routes.display), child: Text(context.tr('Show all stations'))),
      ],
    ),
  );
}

class _CallingPanel extends StatelessWidget {
  const _CallingPanel({required this.board, this.compact = false});

  final DisplayBoard board;

  /// On a phone: its own height, with the number in a fixed box, instead of filling the screen.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final current = board.calling.firstOrNull;
    final alsoCalling = board.calling.skip(1).toList();

    final numberStyle = text.displayLarge!.copyWith(
      fontSize: 200,
      color: Theme.of(context).colorScheme.onSurface,
      letterSpacing: 4,
    );
    final label = current?.label ?? '—';
    final number = AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
      child: Column(
        key: ValueKey(current?.label),
        children: [
          // On a TV the number is shrunk to fit its panel. On a phone it is drawn at the largest size that
          // fits the width, so it stays sharp and keeps clear space around it.
          compact ? _FitWidthText(label, style: numberStyle, maxSize: 120) : Text(label, style: numberStyle),
          if (current?.isPriority ?? false) DisplayBadge('Priority', colors.priority.withValues(alpha: .5)),
          if (current == null)
            Text(
              context.tr('No number called yet'),
              style: text.headlineSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );

    return FlashOnChange(
      value: current?.label,
      builder: (context, flash) => AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        padding: EdgeInsets.all(compact ? 20 : 28),
        decoration: displayPanel(flash: flash, flashColor: colors.called, ink: Theme.of(context).colorScheme.onSurface),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Now calling'),
              style: text.headlineMedium?.copyWith(color: colors.called, fontWeight: FontWeight.w700),
            ),
            if (compact)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(child: number),
              )
            else
              Expanded(
                child: Center(child: FittedBox(child: number)),
              ),
            if (alsoCalling.isNotEmpty)
              _NumberLine(label: context.tr('Also called'), numbers: alsoCalling, color: colors.called),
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

/// One line of text at the largest font size, up to [maxSize], that fits the width it is given.
class _FitWidthText extends StatelessWidget {
  const _FitWidthText(this.text, {required this.style, required this.maxSize});

  final String text;
  final TextStyle style;
  final double maxSize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Measure at size 100, then scale the size to the width (text width grows with font size).
      final painter = TextPainter(
        text: TextSpan(text: text, style: style.copyWith(fontSize: 100)),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final fits = 100 * box.maxWidth / painter.width;
      painter.dispose();
      return Text(text, maxLines: 1, style: style.copyWith(fontSize: fits.clamp(24.0, maxSize).floorToDouble() - 1));
    },
  );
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
  const _NextPanel({required this.board, this.compact = false});

  final DisplayBoard board;

  /// On a phone: rows at their own height instead of sharing the panel's height.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final more = board.waitingCount - board.next.length;

    // On a TV the rows share the panel's height; on a phone each row keeps its own.
    Widget fill(Widget child) => compact ? child : Expanded(child: child);

    return Container(
      padding: EdgeInsets.all(compact ? 20 : 28),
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
            fill(
              Center(
                child: Text(
                  context.tr('No one waiting'),
                  style: text.headlineSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            )
          else
            fill(
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final n in board.next) fill(_nextRow(context, n))],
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

  /// One waiting number, with "Priority" beside it. On a phone the badge moves under the number when the
  /// two do not fit on one line (large text).
  Widget _nextRow(BuildContext context, BoardNumber n) {
    final number = FittedBox(
      alignment: Alignment.centerLeft,
      fit: BoxFit.scaleDown,
      child: Text(
        n.label,
        style: Theme.of(context).textTheme.displayMedium?.copyWith(color: Theme.of(context).colorScheme.onSurface),
      ),
    );
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final badge = DisplayBadge('Priority', colors.priority.withValues(alpha: .5));
    if (compact) {
      return Wrap(
        spacing: 12,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [number, if (n.isPriority) badge],
      );
    }
    return Row(
      children: [
        Expanded(child: number),
        if (n.isPriority) badge,
      ],
    );
  }
}
