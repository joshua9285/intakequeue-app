import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'filipino.dart';

/// The two languages of the patient site and the public pages. The choice is remembered in this browser.
enum AppLanguage {
  english('English'),
  filipino('Filipino');

  const AppLanguage(this.label);

  /// Always written in its own language so a person can find theirs.
  final String label;
}

class LanguageController extends ValueNotifier<AppLanguage> {
  LanguageController([super.value = AppLanguage.english]) : isLocked = false {
    _current = value;
    addListener(() => _current = value);
  }

  /// The language chosen now. Only for text built outside a widget (form error messages); widgets use `context.tr`.
  /// A controller that only says English, for [EnglishOnly]: the language button is hidden under it.
  LanguageController.english() : isLocked = true, super(AppLanguage.english);

  final bool isLocked;

  static AppLanguage get current => englishOnly ? AppLanguage.english : _current;
  static AppLanguage _current = AppLanguage.english;

  /// True while a staff member is logged in: the staff and admin pages are English only, whatever this browser chose.
  static bool staffSignedIn = false;
  static var _englishPages = 0;

  /// For text built outside a widget (form errors, dates): English on the staff pages.
  static bool get englishOnly => staffSignedIn || _englishPages > 0;

  static const _key = 'language';

  static Future<LanguageController> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      return LanguageController(AppLanguage.values.asNameMap()[saved] ?? AppLanguage.english);
    } catch (_) {
      return LanguageController(); // Storage can be blocked by the browser; English still works.
    }
  }

  Future<void> choose(AppLanguage language) async {
    value = language;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, language.name);
    } catch (_) {}
  }
}

class LanguageScope extends InheritedNotifier<LanguageController> {
  const LanguageScope({super.key, required LanguageController controller, required super.child})
    : super(notifier: controller);

  static LanguageController? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LanguageScope>()?.notifier;
}

/// `context.tr('English text')` gives the text in the chosen language.
/// The English sentence is the key, so English can never be missing. A sentence with no Filipino entry stays in English
/// (a test lists those). Values go in as `{name}`: `context.tr('Hello {name}', {'name': first})`.
extension Translate on BuildContext {
  String tr(String english, [Map<String, Object?> values = const {}]) => translate(
    english,
    language: LanguageController.staffSignedIn
        ? AppLanguage.english
        : (LanguageScope.of(this)?.value ?? AppLanguage.english),
    values: values,
  );
}

/// The same lookup without a context: for tests (give the language) and for text built outside a widget such as
/// form error messages (the language chosen now).
String translate(String english, {AppLanguage? language, Map<String, Object?> values = const {}}) {
  language ??= LanguageController.current;
  var text = english;
  if (language == AppLanguage.filipino) {
    text = filipino[english] ?? _fromTemplate(english) ?? english;
  }
  values.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}

/// A sentence with a name or number in it, such as "Hello, Maria". The catalogue holds "Hello, {name}"; this finds it
/// and puts the same words back in. Only entries that contain a `{...}` are tried, so plain text is never changed.
String? _fromTemplate(String english) {
  for (final entry in _templates) {
    final match = entry.pattern.firstMatch(english);
    if (match == null) continue;
    var text = entry.filipino;
    for (var i = 0; i < entry.names.length; i++) {
      // The caught words are translated too, so a weekday or status inside a sentence follows the language.
      text = text.replaceAll('{${entry.names[i]}}', translate(match.group(i + 1)!, language: AppLanguage.filipino));
    }
    return text;
  }
  return null;
}

final _templates = [
  for (final entry in filipino.entries)
    if (entry.key.contains('{')) _Template(entry.key, entry.value),
];

class _Template {
  _Template._(this.pattern, this.names, this.filipino);

  /// Turns "Hello, {name}" into the pattern `^Hello, (.+?)$` and remembers the names in order.
  factory _Template(String english, String filipino) {
    final names = <String>[];
    final source = english.splitMapJoin(
      RegExp(r'\{(\w+)\}'),
      onMatch: (m) {
        names.add(m.group(1)!);
        return '(.+?)';
      },
      onNonMatch: RegExp.escape,
    );
    return _Template._(RegExp('^$source\$', dotAll: true), names, filipino);
  }

  final RegExp pattern;
  final List<String> names;
  final String filipino;
}

/// Keeps a page in English whatever the browser chose: the staff log in and sign up pages. The language button is hidden there.
class EnglishOnly extends StatefulWidget {
  const EnglishOnly({super.key, required this.child});

  final Widget child;

  @override
  State<EnglishOnly> createState() => _EnglishOnlyState();
}

class _EnglishOnlyState extends State<EnglishOnly> {
  final _english = LanguageController.english();

  @override
  void initState() {
    super.initState();
    LanguageController._englishPages++;
  }

  @override
  void dispose() {
    LanguageController._englishPages--;
    _english.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LanguageScope(controller: _english, child: widget.child);
}

/// The English / Filipino choice, shown beside the light and dark button on every page.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = LanguageScope.of(context);
    // Nothing to choose on the staff pages (they are English only).
    if (controller == null || controller.isLocked || LanguageController.staffSignedIn) return const SizedBox.shrink();
    return PopupMenuButton<AppLanguage>(
      tooltip: context.tr('Language'),
      position: PopupMenuPosition.under,
      icon: const Icon(Icons.translate),
      onSelected: controller.choose,
      itemBuilder: (_) => [
        for (final language in AppLanguage.values)
          CheckedPopupMenuItem(value: language, checked: controller.value == language, child: Text(language.label)),
      ],
    );
  }
}
