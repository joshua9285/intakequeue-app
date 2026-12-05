import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';

/// Whether the public top bar has room for all its words. Below this width the pages are behind Menu.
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
