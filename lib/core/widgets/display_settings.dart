import 'package:material_ui/material_ui.dart';

import '../../app/text_size.dart';
import '../../app/theme_mode.dart';
import '../i18n/language.dart';
import 'language_bar.dart';

/// Language, text size, and light or dark: the three choices about how the page looks, behind one button.
/// Every page has this button; the choices apply at once and are remembered in this browser.
/// It fits the screen: the icon and the words where there is room, the icon alone on a small phone (it keeps its
/// name for screen readers and as a tooltip).
class DisplaySettingsButton extends StatelessWidget {
  const DisplaySettingsButton({super.key, this.foregroundColor});

  /// The screen width from which the words fit beside the logo and Menu, before larger text or longer words.
  static const labelWidth = 600.0;

  /// Whether the button shows its words on this screen.
  static bool labelled(BuildContext context) => MediaQuery.sizeOf(context).width >= labelWidth * wordRoom(context);

  /// A quieter colour, for the footer of the queue display.
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final color = foregroundColor ?? Theme.of(context).colorScheme.onSurface;
    const icon = Icon(Icons.display_settings_outlined);
    if (!labelled(context)) {
      return IconButton(
        color: color,
        tooltip: context.tr('Display settings'),
        onPressed: () => showDisplaySettings(context),
        icon: icon,
      );
    }
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: color),
      onPressed: () => showDisplaySettings(context),
      icon: icon,
      label: Text(context.tr('Display settings')),
    );
  }
}

Future<void> showDisplaySettings(BuildContext context) {
  // The language of the page it was opened from: the staff log in page is English only.
  final language = LanguageScope.of(context);
  const settings = _DisplaySettings();
  return showDialog<void>(
    context: context,
    builder: (_) => language == null ? settings : LanguageScope(controller: language, child: settings),
  );
}

class _DisplaySettings extends StatelessWidget {
  const _DisplaySettings();

  @override
  Widget build(BuildContext context) {
    final size = TextSizeScope.of(context);
    final theme = ThemeScope.of(context);
    final language = LanguageScope.of(context);
    // The staff pages are English only.
    final chooseLanguage = language != null && !language.isLocked && !LanguageController.staffSignedIn;
    return AlertDialog(
      title: Text(context.tr('Display settings')),
      scrollable: true,
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (chooseLanguage)
              _Choices<AppLanguage>(
                title: 'Language',
                value: language.value,
                onChosen: language.choose,
                choices: [for (final l in AppLanguage.values) (l, l.label, Icons.translate)],
              ),
            if (size != null)
              _Choices<TextSize>(
                title: 'Text size',
                value: size.value,
                onChosen: size.choose,
                choices: [for (final s in TextSize.values) (s, s.label, Icons.format_size)],
              ),
            if (theme != null)
              _Choices<ThemeMode>(
                title: 'Light or dark mode',
                value: theme.value,
                onChosen: theme.choose,
                choices: const [
                  (ThemeMode.system, 'Same as device', Icons.devices_outlined),
                  (ThemeMode.light, 'Light', Icons.light_mode_outlined),
                  (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
                ],
              ),
          ],
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Done')))],
    );
  }
}

/// One choice out of a few, each a large button with a mark on the chosen one.
class _Choices<T> extends StatelessWidget {
  const _Choices({required this.title, required this.value, required this.onChosen, required this.choices});

  final String title;
  final T value;
  final ValueChanged<T> onChosen;
  final List<(T, String, IconData)> choices;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(context.tr(title), style: text.titleMedium)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (v, label, icon) in choices)
                Semantics(
                  inMutuallyExclusiveGroup: true,
                  selected: v == value,
                  child: OutlinedButton.icon(
                    style: v == value
                        ? OutlinedButton.styleFrom(
                            backgroundColor: scheme.primaryContainer,
                            foregroundColor: scheme.onPrimaryContainer,
                            side: BorderSide(color: scheme.secondary, width: 2),
                          )
                        : OutlinedButton.styleFrom(foregroundColor: scheme.onSurface),
                    onPressed: () => onChosen(v),
                    icon: Icon(v == value ? Icons.check : icon),
                    label: Text(context.tr(label)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
