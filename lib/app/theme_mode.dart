import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
