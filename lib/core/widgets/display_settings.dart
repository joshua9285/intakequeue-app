import 'package:material_ui/material_ui.dart';

import '../../app/text_size.dart';
import '../../app/theme_mode.dart';
import '../i18n/language.dart';

/// Text size, light or dark, and language: the three choices about how the page looks, in one place.
/// Every page has this button; the choices apply at once and are remembered in this browser.
class DisplaySettingsButton extends StatelessWidget {
  const DisplaySettingsButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
    onPressed: () => showDisplaySettings(context),
    icon: const Icon(Icons.text_fields),
    label: Text(context.tr('Display settings')),
  );
}

/// "Text size": the same choices, for the strip under the top bar where the language switch already shows.
class TextSizeButton extends StatelessWidget {
  const TextSizeButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
    onPressed: () => showDisplaySettings(context),
    icon: const Icon(Icons.format_size),
    label: Text(context.tr('Text size')),
  );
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
            if (chooseLanguage)
              _Choices<AppLanguage>(
                title: 'Language',
                value: language.value,
                onChosen: language.choose,
                choices: [for (final l in AppLanguage.values) (l, l.label, Icons.translate)],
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
