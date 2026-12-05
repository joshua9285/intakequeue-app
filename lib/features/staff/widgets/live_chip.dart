import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// "Live", "Sample numbers" or "Reconnecting", at the top right of a staff page.
/// On a plain fill (not a tint of its colour), so the words keep 4.5:1 on the tinted band.
/// Sample numbers is a neutral grey: amber means "Now calling" and "Paused" on these pages.
class LiveChip extends StatelessWidget {
  const LiveChip({super.key, required this.sample, required this.reconnecting});

  final bool sample;
  final bool reconnecting;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).extension<QueueStatusColors>()!;
    final color = reconnecting ? c.skipped : (sample ? c.waiting : c.inService);
    final label = reconnecting ? 'Reconnecting' : (sample ? 'Sample numbers' : 'Live');
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 10, color: color),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                style: TextStyle(color: color, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
