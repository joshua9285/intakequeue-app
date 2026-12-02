import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// The three researchers. Each screen says who builds it.
enum Owner {
  jane('Jane Arianne A. Gaela', Color(0xFF1F5FD6)),
  mark('Mark Joshua B. Cajayon', Color(0xFF0A7F53)),
  daniel('Daniel Alexander M. Virtusio', Color(0xFFC2410C));

  const Owner(this.fullName, this.color);
  final String fullName;
  final Color color;
}

/// A link to another screen, shown as a button on a placeholder.
class PageLink {
  const PageLink(this.label, this.route, {this.icon = Icons.arrow_forward});
  final String label;
  final String route;
  final IconData icon;
}

/// What a not-yet-built screen must do. Keep it in the screen file so the plan lives next to the code.
class ScreenSpec {
  const ScreenSpec({
    required this.title,
    required this.figures,
    required this.owner,
    required this.purpose,
    required this.checklist,
    this.database = const [],
    this.links = const [],
    this.note,
  });

  /// Screen title.
  final String title;

  /// Flowchart figures this screen implements, e.g. 'Fig. 8, 10'.
  final String figures;

  final Owner owner;

  /// One or two sentences: what the user does here.
  final String purpose;

  /// What the finished screen must include, from the flowchart.
  final List<String> checklist;

  /// Database functions, views and tables it uses (supabase/migrations).
  final List<String> database;

  /// Buttons to related screens, so the skeleton can be walked through.
  final List<PageLink> links;

  /// Optional warning shown at the top (e.g. the simulated-data label).
  final String? note;
}

/// Placeholder body for a screen that is not built yet. Replace it with the real screen.
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage(this.spec, {super.key});

  final ScreenSpec spec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Chip(label: 'Placeholder', color: theme.colorScheme.outline, icon: Icons.construction),
                  _Chip(label: spec.figures, color: theme.colorScheme.primary, icon: Icons.account_tree_outlined),
                  _Chip(label: spec.owner.fullName, color: spec.owner.color, icon: Icons.person_outline),
                ],
              ),
              const SizedBox(height: 14),
              Text(spec.title, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(spec.purpose, textAlign: TextAlign.justify, style: text.titleMedium?.copyWith(height: 1.4)),
              if (spec.note != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    spec.note!,
                    textAlign: TextAlign.justify,
                    style: text.bodyLarge?.copyWith(color: theme.colorScheme.onTertiaryContainer),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= 720 && spec.database.isNotEmpty;
                  final checklist = _Section(
                    title: 'Build checklist',
                    child: Column(children: [for (final item in spec.checklist) _Bullet(item)]),
                  );
                  final database = _Section(
                    title: 'Uses from the database',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final name in spec.database)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: SelectableText(name, style: const TextStyle(fontFamily: 'monospace', fontSize: 14)),
                          ),
                      ],
                    ),
                  );
                  if (!wide) {
                    return Column(
                      children: [
                        checklist,
                        if (spec.database.isNotEmpty) ...[const SizedBox(height: 16), database],
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: checklist),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: database),
                    ],
                  );
                },
              ),
              if (spec.links.isNotEmpty) ...[
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final link in spec.links)
                      OutlinedButton.icon(
                        onPressed: () => context.go(link.route),
                        icon: Icon(link.icon),
                        label: Text(link.label),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    ),
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_box_outline_blank, size: 20, color: Theme.of(context).colorScheme.outline),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, textAlign: TextAlign.justify, style: Theme.of(context).textTheme.bodyLarge),
        ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color, required this.icon});
  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      border: Border.all(color: color),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}
