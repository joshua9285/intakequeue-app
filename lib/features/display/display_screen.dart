import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/utils/formatting.dart';
import 'display_board.dart';

/// Now serving: the waiting-area TV for one station (Fig. 15). Owner: Jane Arianne A. Gaela.
///
/// Shows queue numbers only, never names. No login and no buttons; long-press the station name
/// to go back to the station picker. Runs on the dark display theme (AppTheme.display).
///
/// Still to do:
/// - J10: plug in the live source (Supabase Realtime on queue_board) once Daniel's D6 is ready.
/// - Chime when a new number is called (needs a sound file; decide with the team).
class DisplayScreen extends StatefulWidget {
  const DisplayScreen({super.key, required this.stationId, required this.source});

  final String stationId;
  final DisplaySource source;

  @override
  State<DisplayScreen> createState() => _DisplayScreenState();
}

class _DisplayScreenState extends State<DisplayScreen> {
  StreamSubscription<DisplayBoard>? _sub;
  Timer? _clock, _flashTimer;
  DisplayBoard? _board;
  bool _offline = false;
  bool _flash = false;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _subscribe();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) => setState(() => _now = DateTime.now()));
  }

  /// The router keeps this screen when only the station in the URL changes,
  /// so listen to the new station instead of keeping the old one.
  @override
  void didUpdateWidget(DisplayScreen old) {
    super.didUpdateWidget(old);
    if (old.stationId != widget.stationId || old.source != widget.source) {
      _board = null;
      _offline = false;
      _subscribe();
    }
  }

  void _subscribe() {
    _sub?.cancel();
    _sub = widget.source.watch(widget.stationId).listen(_onBoard, onError: (_) => setState(() => _offline = true));
  }

  void _onBoard(DisplayBoard board) {
    final before = _board?.calling.firstOrNull?.label;
    final after = board.calling.firstOrNull?.label;
    setState(() {
      _board = board;
      _offline = false;
      // Highlight the panel for a few seconds whenever a new number is called.
      if (before != null && after != null && before != after) {
        _flash = true;
        _flashTimer?.cancel();
        _flashTimer = Timer(const Duration(seconds: 4), () => setState(() => _flash = false));
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _clock?.cancel();
    _flashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopBar(
            stationName: board?.stationName ?? widget.stationId,
            now: _now,
            offline: _offline,
            sample: widget.source.isSample,
          ),
          const SizedBox(height: 16),
          if (board == null)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else ...[
            if (board.isPaused) const _PausedBanner(),
            Expanded(
              child: LayoutBuilder(
                builder: (context, size) {
                  final calling = _CallingPanel(board: board, flash: _flash);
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
          ],
          const SizedBox(height: 16),
          Text(
            'Please wait for your number. Keep your queue slip with you.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.stationName, required this.now, required this.offline, required this.sample});

  final String stationName;
  final DateTime now;
  final bool offline;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                // Hidden way back to the picker for whoever sets up the TV.
                onLongPress: () => context.go(Routes.display),
                child: Text(stationName, style: text.headlineLarge?.copyWith(fontWeight: FontWeight.w800)),
              ),
              if (sample || offline) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (offline) _Badge('Offline', colors.skipped),
                    if (sample) const _Badge('Sample numbers', Colors.white24),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(Fmt.time(now), style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
            Text(Fmt.date(now), style: text.titleMedium?.copyWith(color: Colors.white70)),
          ],
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
    child: Text(
      label,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white),
    ),
  );
}

class _PausedBanner extends StatelessWidget {
  const _PausedBanner();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: colors.called.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)),
      child: Text(
        'This station is paused for a short while. Please stay in the waiting area.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: colors.called, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _CallingPanel extends StatelessWidget {
  const _CallingPanel({required this.board, required this.flash});

  final DisplayBoard board;
  final bool flash;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<QueueStatusColors>()!;
    final current = board.calling.firstOrNull;
    final alsoCalling = board.calling.skip(1).toList();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: flash ? colors.called.withValues(alpha: .22) : Colors.white.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: flash ? colors.called : Colors.white12, width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Now calling',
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
                        style: text.displayLarge?.copyWith(fontSize: 200, color: Colors.white, letterSpacing: 4),
                      ),
                      if (current?.isPriority ?? false) _Badge('Priority', colors.priority.withValues(alpha: .5)),
                      if (current == null)
                        Text('No number called yet', style: text.headlineSmall?.copyWith(color: Colors.white70)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (alsoCalling.isNotEmpty) _NumberLine(label: 'Also called', numbers: alsoCalling, color: colors.called),
          if (board.inService.isNotEmpty) ...[
            const SizedBox(height: 8),
            _NumberLine(label: 'In service', numbers: board.inService, color: colors.inService),
          ],
        ],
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
          label,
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
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12, width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Next',
            style: text.headlineMedium?.copyWith(color: colors.waiting, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          if (board.next.isEmpty)
            Expanded(
              child: Center(
                child: Text('No one waiting', style: text.headlineSmall?.copyWith(color: Colors.white70)),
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
                              child: Text(n.label, style: text.displayMedium?.copyWith(color: Colors.white)),
                            ),
                          ),
                          if (n.isPriority) _Badge('Priority', colors.priority.withValues(alpha: .5)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (more > 0) Text('+ $more more waiting', style: text.titleLarge?.copyWith(color: Colors.white70)),
        ],
      ),
    );
  }
}
