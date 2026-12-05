import 'package:material_ui/material_ui.dart';

import '../constants.dart';

/// The required label on every prediction output and on simulated datasets.
/// Do not remove or reword it (AGENTS.md, Chapter I Definitions).
class SimulatedDataLabel extends StatelessWidget {
  const SimulatedDataLabel({super.key, this.pilot = false});

  /// A trend from the pilot records instead of a simulated dataset: the wording says so.
  final bool pilot;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(pilot ? Icons.fact_check_outlined : Icons.science_outlined, size: 18, color: scheme.onTertiaryContainer),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              pilot ? AppText.pilotTrendLabel : AppText.simulatedLabel,
              style: TextStyle(color: scheme.onTertiaryContainer, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
