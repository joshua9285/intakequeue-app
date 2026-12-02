import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import 'display_board.dart';

/// Public queue display: choose which station this TV shows (Fig. 15). Owner: Jane Arianne A. Gaela.
/// No login. The stations come from the `stations` table, which anyone may read.
class DisplayPickerScreen extends StatefulWidget {
  const DisplayPickerScreen({super.key, required this.source});

  final DisplaySource source;

  @override
  State<DisplayPickerScreen> createState() => _DisplayPickerScreenState();
}

class _DisplayPickerScreenState extends State<DisplayPickerScreen> {
  late Future<List<DisplayStation>> _stations = widget.source.stations();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Public queue display', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              'Choose the station this screen shows. It shows queue numbers only, never names. '
              'On the waiting-area TV, press F11 for full screen.',
              style: text.bodyLarge,
            ),
            if (widget.source.isSample) ...[
              const SizedBox(height: 12),
              Text(
                'Sample numbers: the live queue is not connected yet.',
                style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 24),
            FutureBuilder(
              future: _stations,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Column(
                    children: [
                      const Text('Could not load the stations. Check the internet connection.'),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => setState(() => _stations = widget.source.stations()),
                        child: const Text('Try again'),
                      ),
                    ],
                  );
                }
                final stations = snap.data;
                if (stations == null) return const Center(child: CircularProgressIndicator());
                if (stations.isEmpty) {
                  return const Text('No stations yet. The admin adds them in Admin > Stations.');
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final s in stations) ...[
                      FilledButton.tonal(
                        onPressed: () => context.go(Routes.displayFor(s.stationId)),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.tv),
                            const SizedBox(width: 16),
                            Expanded(child: Text(s.name, style: const TextStyle(fontSize: 18))),
                            if (s.isPaused) const Text('Paused'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
