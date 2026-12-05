import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';

/// One row of the phone menu. [apart] puts a line above it (log out is never next to the pages).
class MenuEntry {
  const MenuEntry(this.label, this.icon, this.onTap, {this.apart = false});

  final String label;
  final IconData icon;

  /// Runs after the menu closes.
  final VoidCallback onTap;
  final bool apart;
}

/// "Menu" in the top bar of a phone: a word, not only three lines. Opens the rest of the pages from the bottom,
/// where the thumb is. With only one entry there is nothing to choose from, so the entry is the button itself.
class MenuButton extends StatelessWidget {
  const MenuButton({super.key, required this.entries});

  final List<MenuEntry> entries;

  @override
  Widget build(BuildContext context) => entries.length == 1
      ? TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
          onPressed: entries.single.onTap,
          icon: Icon(entries.single.icon),
          label: Text(context.tr(entries.single.label)),
        )
      : _menu(context);

  Widget _menu(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
    onPressed: () async {
      // The menu speaks the language of its page.
      final tr = context.tr;
      final chosen = await showModalBottomSheet<MenuEntry>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
        builder: (c) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final e in entries) ...[
                  if (e.apart) const Divider(height: 17, indent: 16, endIndent: 16),
                  ListTile(
                    minTileHeight: 56,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    leading: Icon(e.icon),
                    title: Text(tr(e.label), style: Theme.of(c).textTheme.bodyLarge),
                    onTap: () => Navigator.pop(c, e),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
      chosen?.onTap();
    },
    icon: const Icon(Icons.menu),
    label: Text(context.tr('Menu')),
  );
}
