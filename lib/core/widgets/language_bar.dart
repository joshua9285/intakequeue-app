import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';
import 'display_settings.dart';

/// Whether the public top bar has room for all its words. Below this width the pages are behind Menu,
/// and the language switch moves to its own strip under the bar ([LanguageBar]).
bool publicBarIsWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 1160 * wordRoom(context);

/// How much more room the words of a top bar need than English at normal size: larger text needs more, and
/// Filipino words run about a fifth longer.
double wordRoom(BuildContext context) {
  final filipino = LanguageScope.of(context)?.value == AppLanguage.filipino && languageChoiceShown(context);
  return MediaQuery.textScalerOf(context).scale(16) / 16 * (filipino ? 1.2 : 1.0);
}

/// True where the patient may choose the language: not on the English-only staff pages.
bool languageChoiceShown(BuildContext context) {
  final language = LanguageScope.of(context);
  return language != null && !language.isLocked && !LanguageController.staffSignedIn;
}

/// The settings button next to the language switch: "Text size" when the switch is already showing, so the bar
/// stays short, otherwise "Display settings".
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) =>
      languageChoiceShown(context) ? const TextSizeButton() : const DisplaySettingsButton();
}

/// English or Filipino, always in view: one tap, each word written in its own language.
/// English stays the first choice. Hidden on the English-only staff pages.
/// Two buttons in a Wrap rather than one segmented bar, so at large text sizes the second one moves to its own line
/// instead of running off a narrow phone screen.
class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key, this.showIcon = false});

  /// The translate sign in front, which people know even when they cannot read the words around it.
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final language = LanguageScope.of(context);
    if (language == null || !languageChoiceShown(context)) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: context.tr('Language'),
      container: true,
      explicitChildNodes: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (showIcon)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ExcludeSemantics(child: Icon(Icons.translate, size: 22, color: scheme.onSurfaceVariant)),
            ),
          for (final l in AppLanguage.values)
            _Choice(language: l, selected: language.value == l, onTap: () => language.choose(l)),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.language, required this.selected, required this.onTap});

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The language's own name, so a person can find theirs whatever is showing now.
    final label = Text(
      language.label,
      style: const TextStyle(fontFamily: 'Atkinson', fontWeight: FontWeight.w700),
    );
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
      side: WidgetStatePropertyAll(BorderSide(color: selected ? scheme.primary : scheme.outline, width: 1.5)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
    );
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: selected
          ? FilledButton(onPressed: onTap, style: style, child: label)
          : OutlinedButton(
              onPressed: onTap,
              style: style.copyWith(foregroundColor: WidgetStatePropertyAll(scheme.onSurface)),
              child: label,
            ),
    );
  }
}

/// The strip under the top bar on phones and tablets: the language switch and the text size, where a first-time
/// visitor sees them before anything else. On wide screens both are in the top bar instead.
class LanguageBar extends StatelessWidget {
  const LanguageBar({super.key});

  @override
  Widget build(BuildContext context) {
    if (publicBarIsWide(context) || !languageChoiceShown(context)) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final double edge = MediaQuery.sizeOf(context).width >= 700 ? 24 : 20;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(edge, 6, edge - 8, 6),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [const LanguageToggle(showIcon: true), const TextSizeButton()],
        ),
      ),
    );
  }
}
