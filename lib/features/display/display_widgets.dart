import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import '../../app/theme.dart';
import '../../core/utils/formatting.dart';
import 'chime.dart';
import 'display_board.dart';

/// Connection state shown on every display screen.
class LiveStatus {
  const LiveStatus({required this.sample, required this.reconnecting, required this.now, this.lastUpdate});

  final bool sample;

  /// The connection dropped; the numbers on screen are from [lastUpdate].
  final bool reconnecting;
  final DateTime now;
  final DateTime? lastUpdate;

  /// "Live · last update 9:42 AM", "Sample numbers · …" or "Reconnecting · last update 9:42 AM".
  String get line {
    final when = lastUpdate == null ? '' : ' · ${translate('last update')} ${Fmt.time(lastUpdate!)}';
    if (reconnecting) return '${translate('Reconnecting')}$when';
    return '${translate(sample ? 'Sample numbers' : 'Live')}$when';
  }
}

/// Listens to the display source and rebuilds with the latest snapshot. Keeps the last numbers on
/// screen when the connection drops, and ticks a clock every 15 seconds.
class LiveDisplay extends StatefulWidget {
  const LiveDisplay({super.key, required this.source, required this.builder, this.waiting});

  final DisplaySource source;
  final Widget Function(BuildContext context, DisplaySnapshot snapshot, LiveStatus status) builder;

  /// Shown until the first numbers arrive. A spinner when not given.
  final Widget Function(BuildContext context, bool reconnecting)? waiting;

  @override
  State<LiveDisplay> createState() => _LiveDisplayState();
}

class _LiveDisplayState extends State<LiveDisplay> {
  StreamSubscription<DisplaySnapshot>? _sub;
  Timer? _clock;
  DisplaySnapshot? _snapshot;
  DateTime? _lastUpdate;
  bool _reconnecting = false;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _listen();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void didUpdateWidget(LiveDisplay old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _listen();
  }

  void _listen() {
    _sub?.cancel();
    _sub = widget.source.watch().listen(
      (s) => setState(() {
        _snapshot = s;
        _lastUpdate = DateTime.now();
        _reconnecting = false;
      }),
      onError: (_) => setState(() => _reconnecting = true),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    if (snapshot == null) {
      if (widget.waiting case final waiting?) return waiting(context, _reconnecting);
      return Center(
        child: _reconnecting
            ? Text(context.tr('Connecting to the queue…'), style: Theme.of(context).textTheme.headlineSmall)
            : const CircularProgressIndicator(),
      );
    }
    final status = LiveStatus(
      sample: widget.source.isSample,
      reconnecting: _reconnecting,
      now: _now,
      lastUpdate: _lastUpdate,
    );
    return widget.builder(context, snapshot, status);
  }
}

/// Title on the left, clock and connection line on the right. On a narrow screen the clock moves
/// under the title so the title keeps its width.
class DisplayHeader extends StatelessWidget {
  const DisplayHeader({super.key, required this.title, required this.status, this.onLongPressTitle});

  final String title;
  final LiveStatus status;

  /// Hidden action for whoever sets up the TV (long-press the title).
  final VoidCallback? onLongPressTitle;

  @override
  Widget build(BuildContext context) {
    final heading = GestureDetector(
      onLongPress: onLongPressTitle,
      child: Text(context.tr(title), style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
    );
    return LayoutBuilder(
      builder: (context, size) => size.maxWidth >= 700
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: heading),
                const SizedBox(width: 16),
                // A long connection line (Filipino, large text) wraps instead of running off the screen.
                // The clock keeps to the right edge, in line with the last card.
                Expanded(child: Align(alignment: Alignment.topRight, child: ClockAndStatus(status))),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [heading, const SizedBox(height: 8), ClockAndStatus(status, alignEnd: false)],
            ),
    );
  }
}

/// Clock and connection line.
class ClockAndStatus extends StatelessWidget {
  const ClockAndStatus(this.status, {super.key, this.alignEnd = true});

  final LiveStatus status;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(Fmt.time(status.now), style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
        Text(
          context.tr(status.line),
          textAlign: alignEnd ? TextAlign.end : TextAlign.start,
          style: text.titleMedium?.copyWith(
            color: status.reconnecting ? colors.skipped : Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: status.reconnecting ? FontWeight.w700 : null,
          ),
        ),
      ],
    );
  }
}

/// Disruption messages and "station paused", shown only while there is something to say.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner(this.messages, {super.key});

  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: colors.called.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          for (final m in messages)
            Text(
              m,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: colors.called, fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }
}

/// Highlights its child for a few seconds whenever [value] changes (a new number is called), with the chime
/// when the sound is on.
class FlashOnChange extends StatefulWidget {
  const FlashOnChange({super.key, required this.value, required this.builder});

  final String? value;
  final Widget Function(BuildContext context, bool flash) builder;

  @override
  State<FlashOnChange> createState() => _FlashOnChangeState();
}

class _FlashOnChangeState extends State<FlashOnChange> {
  Timer? _timer;
  bool _flash = false;

  @override
  void didUpdateWidget(FlashOnChange old) {
    super.didUpdateWidget(old);
    if (old.value != null && widget.value != null && old.value != widget.value) {
      _flash = true;
      DisplayChime.instance.play(); // only when the sound was turned on
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 4), () => setState(() => _flash = false));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _flash);
}

/// Small coloured label: context.tr('Priority'), "Paused".
class DisplayBadge extends StatelessWidget {
  const DisplayBadge(this.label, this.color, {super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
    child: Text(
      context.tr(label),
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: _textOn(Color.alphaBlend(color, Theme.of(context).colorScheme.surface)),
      ),
    ),
  );
}

/// The small purple "P" beside a waiting number in the priority lane, the same colour as the "Priority" badge.
/// [size] is the font size of the number it sits beside.
class PriorityMark extends StatelessWidget {
  const PriorityMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).extension<QueueStatusColors>()!.priority.withValues(alpha: .5);
    return Semantics(
      label: context.tr('Priority'),
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: size * .22, vertical: size * .04),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * .2)),
          child: Text(
            'P',
            style: TextStyle(
              fontSize: size * .6,
              height: 1.2,
              fontWeight: FontWeight.w800,
              color: _textOn(Color.alphaBlend(color, Theme.of(context).colorScheme.surface)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The panel look shared by station cards.
/// [ink] is the text colour of the current theme (white on the dark display, dark on the light one).
BoxDecoration displayPanel({required bool flash, required Color flashColor, required Color ink}) => BoxDecoration(
  color: flash ? flashColor.withValues(alpha: .22) : ink.withValues(alpha: .05),
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: flash ? flashColor : ink.withValues(alpha: .14), width: 3),
);

/// White or dark text, whichever reads better on [background] (status colours are pale in light mode).
Color _textOn(Color background) {
  const dark = Color(0xFF1B3A44);
  double ratio(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
  }

  return ratio(Colors.white, background) >= ratio(dark, background) ? Colors.white : dark;
}
