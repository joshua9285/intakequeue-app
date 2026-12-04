import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import 'nav_item.dart';

/// The width of a side menu: a little wider when the words are larger.
double navWidth(BuildContext context, double normal) =>
    normal * (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.4);

/// One page in a side menu: an icon and a word, 50 high. The open page has a filled background and a bold word.
class NavTile extends StatelessWidget {
  const NavTile({super.key, required this.item, required this.onTap, this.selected = false});

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(item.icon, size: 24, color: color),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        context.tr(item.label),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          height: 1.25,
                          color: color,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
