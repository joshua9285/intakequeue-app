import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/page_parts.dart' show StatusPill;
import '../../../data/models/desk.dart';
import 'door_panel.dart';
import '../../../core/widgets/paragraph.dart';

/// The queue number to tell the patient, large, with where to go first (Check in, Walk-in).
/// [onNext] clears the page for the next patient.
class IssuedNumberPanel extends StatelessWidget {
  const IssuedNumberPanel({super.key, required this.issued, required this.onNext, this.already = false});

  final IssuedNumber issued;
  final VoidCallback onNext;

  /// Checked in earlier today: the same number again.
  final bool already;

  @override
  Widget build(BuildContext context) => DoorPanel(
    child: Builder(
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Queue number', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            Semantics(
              liveRegion: true,
              child: Text(
                issued.queueLabel ?? '–',
                style: text.displayLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
            if (already)
              Text('Already checked in today', style: text.titleLarge)
            else ...[
              if (issued.firstStation != null) Text('Go to ${issued.firstStation}', style: text.titleLarge),
              if (issued.isPriority) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: StatusPill('Priority lane', Theme.of(context).extension<QueueStatusColors>()!.called),
                ),
              ],
              const SizedBox(height: 10),
              Paragraph('Tell the patient this number. It stays the same for the whole visit.', style: text.bodyLarge),
            ],
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(onPressed: onNext, child: const Text('Next patient')),
            ),
          ],
        );
      },
    ),
  );
}
