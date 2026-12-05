import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import 'nav_item.dart';

/// The width of a side menu: a little wider when the words are larger.
double navWidth(BuildContext context, double normal) =>
    normal * (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.4);

/// One page in a side menu: an icon and a word, 50 high. The open page has a filled background and a bold word.
/// A [count] above 0 shows at the end, like the staff accounts waiting for approval.
class NavTile extends StatelessWidget {
  const NavTile({super.key, required this.item, required this.onTap, this.selected = false, this.count = 0});

  final NavItem item;
  final bool selected;
  final VoidCallback onTap;
  final int count;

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
                    if (count > 0) ...[
                      const SizedBox(width: 8),
                      // Read after the label: "Staff accounts, 2 waiting".
                      Semantics(
                        label: '$count waiting',
                        excludeSemantics: true,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 24),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            '$count',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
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
