import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/role_guard.dart';
import '../../app/routes.dart';
import '../../app/session.dart';
import '../i18n/language.dart';
import 'app_logo.dart';
import 'display_settings.dart';
import 'language_bar.dart';
import 'menu_sheet.dart';

/// Top bar of every public page: the logo on the left; the pages, display settings and log in on the right.
/// On a phone the pages are behind one button that says Menu.
class PublicBar extends StatelessWidget implements PreferredSizeWidget {
  const PublicBar({super.key, this.onHome, this.logIn = true, this.onLanding = false});

  /// What Home does when the page is already the home page.
  final VoidCallback? onHome;

  /// The log in button. Off on the queue display, which is often a TV in the waiting area.
  final bool logIn;

  /// The landing page already has the log in buttons and a link to the full queue display in its body,
  /// so the bar leaves those two out there.
  final bool onLanding;

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) {
    // Lines up with the page below.
    final double edge = MediaQuery.sizeOf(context).width >= 700 ? 24 : 20;
    // Larger words need more room before the bar can show them all. Narrower, the language switch is in the strip
    // under the bar (LanguageBar).
    final wide = publicBarIsWide(context);
    final scheme = Theme.of(context).colorScheme;
    final session = SessionScope.maybeOf(context)?.snapshot;
    final loggedIn = session != null && session.isLoggedIn;
    final home = onHome ?? () => context.go(Routes.landing);
    final (String, IconData, String) enter = loggedIn
        ? ('My page', Icons.person_outline, homeFor(session))
        : ('Log in', Icons.login, Routes.login);
    // Someone already signed in still needs the way back to their own page.
    final showEnter = logIn && (loggedIn || !onLanding);
    final showDisplay = !onLanding;

    Widget item(String label, VoidCallback onPressed) => TextButton(
      style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
      onPressed: onPressed,
      child: Text(context.tr(label)),
    );

    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: preferredSize.height,
      titleSpacing: edge,
      title: const AppLogo(),
      actions: [
        if (wide) ...[
          item('Home', home),
          if (showDisplay) item('Queue Display', () => context.go(Routes.display)),
          item('Help', () => context.go(Routes.help)),
          // The pages, then the settings for this screen.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(height: 28, child: VerticalDivider(width: 1, color: scheme.outline)),
          ),
          const LanguageToggle(),
          const SizedBox(width: 8),
          const SettingsButton(),
          if (showEnter) ...[
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(64, 48),
                foregroundColor: scheme.onSurface,
                side: BorderSide(color: scheme.onSurface, width: 1.5),
              ),
              onPressed: () => context.go(enter.$3),
              child: Text(context.tr(enter.$1)),
            ),
          ],
        ] else
          MenuButton(
            entries: [
              MenuEntry('Home', Icons.home_outlined, home),
              if (showDisplay) MenuEntry('Queue Display', Icons.tv_outlined, () => context.go(Routes.display)),
              MenuEntry('Help', Icons.help_outline, () => context.go(Routes.help)),
              if (showEnter) MenuEntry(enter.$1, enter.$2, () => context.go(enter.$3)),
              // The strip under the bar (LanguageBar) already has the language and Text size; only where it is
              // hidden (the English-only staff pages) does the menu need the settings.
              if (!languageChoiceShown(context))
                MenuEntry('Display settings', Icons.text_fields, () => showDisplaySettings(context), apart: true),
            ],
          ),
        SizedBox(width: wide ? edge : edge - 12),
      ],
    );
  }
}
