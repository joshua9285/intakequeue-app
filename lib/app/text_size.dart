import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How large the words are, on every page. For older patients and for staff who read from a distance.
enum TextSize {
  normal('Normal', 1),
  large('Large', 1.15),
  extraLarge('Extra large', 1.3);

  const TextSize(this.label, this.factor);

  final String label;
  final double factor;
}

/// The chosen text size. The choice is remembered in this browser.
class TextSizeController extends ValueNotifier<TextSize> {
  TextSizeController([super.value = TextSize.normal]);

  static const _key = 'text_size';

  static Future<TextSizeController> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      return TextSizeController(TextSize.values.asNameMap()[saved] ?? TextSize.normal);
    } catch (_) {
      return TextSizeController(); // Storage can be blocked by the browser; normal size still works.
    }
  }

  Future<void> choose(TextSize size) async {
    value = size;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, size.name);
    } catch (_) {}
  }
}

class TextSizeScope extends InheritedNotifier<TextSizeController> {
  const TextSizeScope({super.key, required TextSizeController controller, required super.child})
    : super(notifier: controller);

  static TextSizeController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TextSizeScope>()?.notifier;
}

/// Makes the text of everything below follow the chosen size, on top of the size set in the device.
class TextSizeApplied extends StatelessWidget {
  const TextSizeApplied({super.key, required this.child});

  /// The pages are tested up to 200%; both sizes together stop there.
  static const _most = 2.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final factor = TextSizeScope.of(context)?.value.factor ?? 1;
    final device = MediaQuery.textScalerOf(context);
    if (factor == 1) return child;
    final own = device.scale(16) / 16;
    final both = own >= _most ? own : (own * factor).clamp(1.0, _most);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(both)),
      child: child,
    );
  }
}
