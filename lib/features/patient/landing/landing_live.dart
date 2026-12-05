import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/constants.dart';
import '../../../core/i18n/language.dart';
import '../../../core/utils/formatting.dart';
import '../../../core/utils/opening_hours.dart';
import '../../../data/repositories/help_source.dart';
import '../../display/display_board.dart';
import '../../display/display_widgets.dart';
import '../../../core/widgets/paragraph.dart';

/// The numbers being served right now, the first thing a patient looks for. The same data as the queue display:
/// queue numbers, stations and their status only, never names.
class LandingLive extends StatefulWidget {
  const LandingLive({super.key, required this.source, this.hours});

  final DisplaySource source;

  /// The RHU's opening hours. Outside them the panel says when it opens instead of showing the last numbers.
  /// Without it the panel always shows the stations.
  final HelpSource? hours;

  @override
  State<LandingLive> createState() => _LandingLiveState();
}

class _LandingLiveState extends State<LandingLive> {
  List<OpeningDay> _hours = const [];

  @override
  void initState() {
    super.initState();
    _loadHours();
  }

  Future<void> _loadHours() async {
    try {
      final info = await widget.hours?.load();
      if (mounted && info != null) setState(() => _hours = info.hours);
    } catch (_) {
      // Without the hours the panel shows the stations, as before.
    }
  }

  @override
  Widget build(BuildContext context) => LiveDisplay(
    source: widget.source,
    waiting: (context, reconnecting) => _Panel(
      status: reconnecting ? context.tr('Connecting to the queue…') : context.tr('Loading'),
      rows: [for (var i = 0; i < 4; i++) const _EmptyRow()],
    ),
    builder: (context, snapshot, live) {
      // Opening hours are in Philippine time, whatever the phone's own clock zone. Sample numbers (demos and
      // tests) are always shown.
      final closed = live.sample ? null : closedUntil(_hours, live.now.toUtc().add(const Duration(hours: 8)));
      return _Panel(
        status: context.tr(live.line),
        alert: live.reconnecting,
        notices: snapshot.noticesFor(),
        rows: closed == null ? [for (final b in snapshot.boards) _StationRow(b)] : [_ClosedRow(closed)],
      );
    },
  );
}

/// In place of the stations while the RHU is closed: no numbers are being served.
class _ClosedRow extends StatelessWidget {
  const _ClosedRow(this.next);

  final NextOpening next;

  static const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final time = Fmt.clock(next.opensAt);
    final when = switch (next.daysFromNow) {
      0 => context.tr('Opens today at {time}.', {'time': time}),
      1 => context.tr('Opens tomorrow at {time}.', {'time': time}),
      _ => context.tr('Opens {day} at {time}.', {'day': context.tr(_weekdays[next.weekday - 1]), 'time': time}),
    };
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 22),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ExcludeSemantics(child: Icon(Icons.nightlight_outlined, color: Palette.sky, size: 28)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('The RHU is closed now.'),
                    style: text.titleMedium?.copyWith(color: Palette.mist, height: 1.3),
                  ),
                  const SizedBox(height: 2),
                  Paragraph(when, style: text.bodyLarge?.copyWith(color: Palette.line, height: 1.4)),
                  const SizedBox(height: 8),
                  Paragraph(
                    context.tr('You can still book a visit for another day.'),
                    style: text.bodyMedium?.copyWith(color: Palette.line, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.status, required this.rows, this.alert = false, this.notices = const []});

  final String status;
  final bool alert;
  final List<String> notices;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const edge = Color(0xFF2B4C57);
    return Container(
      decoration: BoxDecoration(
        color: dark ? Palette.nightCard : Palette.ink,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: edge),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(context.tr('Now serving'), style: text.headlineSmall?.copyWith(color: Palette.mist)),
                ),
                Paragraph(context.tr(AppText.siteName), style: text.bodyMedium?.copyWith(color: Palette.line)),
              ],
            ),
          ),
          for (final n in notices)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: QueueStatusColors.dark.called),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Paragraph(
                      n,
                      style: text.bodyMedium?.copyWith(
                        color: QueueStatusColors.dark.called,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          for (final row in rows) ...[const Divider(height: 1, thickness: 1, color: edge), row],
          const Divider(height: 1, thickness: 1, color: edge),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 12, 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Paragraph(
                  status,
                  style: text.bodySmall?.copyWith(
                    color: alert ? QueueStatusColors.dark.called : Palette.line,
                    fontWeight: alert ? FontWeight.w700 : null,
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Palette.sky),
                  onPressed: () => context.go(Routes.display),
                  icon: const Icon(Icons.tv_outlined),
                  label: Text(context.tr('Open the queue display')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One station: its name, whether it is calling, the number, and who comes next.
class _StationRow extends StatelessWidget {
  const _StationRow(this.board);

  final DisplayBoard board;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final calling = board.calling.firstOrNull;
    final number = calling ?? board.inService.firstOrNull;
    final still = MediaQuery.disableAnimationsOf(context);
    const c = QueueStatusColors.dark;
    final (String word, Color color) = board.isPaused
        ? ('Paused', c.called)
        : calling != null
        // The same word as the queue display, so the card and the TV say the same thing.
        ? ('Now calling', c.called)
        : number != null
        ? ('In service', c.inService)
        : ('No number called yet', Palette.line);
    final next = board.next.take(3).map((n) => n.label).join(', ');
    return MergeSemantics(
      child: FlashOnChange(
        value: calling?.label,
        builder: (context, flash) => AnimatedContainer(
          duration: Duration(milliseconds: still ? 0 : 240),
          color: flash ? Palette.teal.withValues(alpha: .55) : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(board.stationName),
                      style: text.titleMedium?.copyWith(color: Palette.mist, height: 1.25),
                    ),
                    Paragraph(context.tr(word), style: text.bodyMedium?.copyWith(color: color, height: 1.35)),
                    if (next.isNotEmpty)
                      Paragraph(
                        context.tr('Next: {numbers}', {'numbers': next}),
                        style: text.bodySmall?.copyWith(color: Palette.line, height: 1.35),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              if (number != null)
                Expanded(
                  flex: 5,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      number.label,
                      style: text.displayMedium?.copyWith(
                        fontSize: 48,
                        height: 1.1,
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The space of a station until its number is known.
class _EmptyRow extends StatelessWidget {
  const _EmptyRow();

  @override
  Widget build(BuildContext context) {
    Widget block(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: const Color(0xFF2B4C57), borderRadius: BorderRadius.circular(6)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
      child: Row(children: [block(120, 18), const Spacer(), block(110, 40)]),
    );
  }
}
