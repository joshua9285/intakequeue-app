import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/i18n/language.dart';

/// Light, dark, or the same as the device. The choice is remembered in this browser.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController([super.value = ThemeMode.system]);

  static const _key = 'theme_mode';

  static Future<ThemeController> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      return ThemeController(ThemeMode.values.asNameMap()[saved] ?? ThemeMode.system);
    } catch (_) {
      return ThemeController(); // Storage can be blocked by the browser; the theme still works.
    }
  }

  Future<void> choose(ThemeMode mode) async {
    value = mode;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, mode.name);
    } catch (_) {}
  }
}

class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({super.key, required ThemeController controller, required super.child})
    : super(notifier: controller);

  static ThemeController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ThemeScope>()?.notifier;
}

/// The light and dark choice, shown on every page.
class ThemeButton extends StatelessWidget {
  const ThemeButton({super.key});

  static const _choices = [
    (ThemeMode.system, 'Same as device', Icons.devices_outlined),
    (ThemeMode.light, 'Light', Icons.light_mode_outlined),
    (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final controller = ThemeScope.of(context);
    if (controller == null) return const SizedBox.shrink();
    return PopupMenuButton<ThemeMode>(
      tooltip: context.tr('Light or dark mode'),
      position: PopupMenuPosition.under,
      icon: Icon(
        Theme.of(context).brightness == Brightness.dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
      ),
      onSelected: controller.choose,
      itemBuilder: (_) => [
        for (final (mode, label, icon) in _choices)
          CheckedPopupMenuItem(
            value: mode,
            checked: controller.value == mode,
            child: Row(
              children: [
                Icon(icon),
                const SizedBox(width: 12),
                Flexible(child: Text(context.tr(label))),
              ],
            ),
          ),
      ],
    );
  }
}
