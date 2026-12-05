import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';
import '../../app/theme.dart';
import '../../data/repositories/connection_watch.dart';
import 'paragraph.dart';

/// What a patient is told when the system is not working normally (flowchart: system outage).
/// Two cases, shown above every patient page:
/// - the RHU is working on paper (staff opened an outage): go to the front desk for a number by hand;
/// - this phone cannot reach the server for a while: the numbers on screen may be out of date.
/// Nothing is shown when all is well. [workingOnPaper] is asked now and every [every] after that; a failed
/// question changes nothing (the offline notice covers a lost connection).
class PatientNoticeBar extends StatefulWidget {
  const PatientNoticeBar({super.key, required this.workingOnPaper, this.every = const Duration(seconds: 60)});

  final Future<bool> Function() workingOnPaper;
  final Duration every;

  @override
  State<PatientNoticeBar> createState() => _PatientNoticeBarState();
}

class _PatientNoticeBarState extends State<PatientNoticeBar> {
  bool _paper = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _ask();
    _timer = Timer.periodic(widget.every, (_) => _ask());
  }

  Future<void> _ask() async {
    try {
      final paper = await widget.workingOnPaper();
      if (mounted && paper != _paper) setState(() => _paper = paper);
    } catch (_) {
      // Keep what was shown before.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offline = ConnectionScope.maybeOf(context)?.offline ?? false;
    if (!_paper && !offline) return const SizedBox.shrink();
    // Never more than 45% of the screen: with large text on a small phone the notices scroll, and the page keeps its room.
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_paper)
              _Notice(
                icon: Icons.edit_note_outlined,
                title: context.tr('The RHU is working on paper for now'),
                message:
                    'Please go to the front desk. Staff will give you a queue number by hand. '
                    'The numbers on this site may not show your turn until the system is back.',
              ),
            if (offline)
              _Notice(
                icon: Icons.wifi_off_outlined,
                title: context.tr('Can\'t reach the server'),
                message:
                    'The numbers below may be out of date. Check your internet connection. '
                    'If you are at the RHU, ask the front desk.',
              ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final amber = Theme.of(context).extension<QueueStatusColors>()!.called;
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: amber.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: amber),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: Icon(icon, color: amber)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr(title), style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Paragraph(context.tr(message), style: text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
