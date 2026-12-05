import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/language.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/confirm_log_out.dart';
import '../../core/widgets/display_settings.dart';
import '../../core/widgets/language_bar.dart';
import '../../core/widgets/menu_sheet.dart';
import '../../core/widgets/patient_notice_bar.dart';
import '../routes.dart';
import 'nav_item.dart';
import 'nav_tile.dart';

const _items = [
  NavItem('Home', Icons.home_outlined, Routes.patient),
  NavItem('Book', Icons.event_available_outlined, Routes.patientBook),
  NavItem('My queue', Icons.confirmation_number_outlined, Routes.patientQueue),
  NavItem('Family', Icons.family_restroom_outlined, Routes.patientFamily),
  NavItem('Account', Icons.person_outline, Routes.patientProfile),
];

/// Pages that are not in the bar light up the tab they are reached from, never Home by mistake.
const _parentTab = {
  Routes.patientAppointments: Routes.patientBook,
  Routes.patientVisits: Routes.patientProfile,
  Routes.patientPrivacy: Routes.patientProfile,
};

/// Frame of the patient site: a bottom bar on phones, a side menu on wide screens. The same five pages in both.
/// Log out is kept apart from the pages.
class PatientShell extends StatelessWidget {
  const PatientShell({super.key, required this.location, required this.child, this.workingOnPaper});

  final String location;

  /// Asks whether the RHU is working on paper, for the notice above every page. No notice when not given.
  final Future<bool> Function()? workingOnPaper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final index = selectedNavIndex(_items, _parentTab[location] ?? location);
    final wide = MediaQuery.sizeOf(context).width >= 840;
    void go(int i) => context.go(_items[i].route);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 68,
        titleSpacing: wide ? 24 : 16,
        title: AppLogo(suffix: wide ? 'Patient' : null),
        actions: [
          if (wide) ...[
            // The switch needs more room with larger text. Narrower, it is in the strip under the bar (LanguageBar).
            if (publicBarIsWide(context)) ...[
              const LanguageToggle(),
              const SizedBox(width: 8),
              const SettingsButton(),
            ] else if (!languageChoiceShown(context))
              // Otherwise the strip under the bar has Text size, and a second button here would open the same.
              const DisplaySettingsButton(),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
              onPressed: () => confirmLogOut(context),
              icon: const Icon(Icons.logout),
              label: Text(context.tr('Log out')),
            ),
            const SizedBox(width: 16),
          ] else ...[
            MenuButton(
              entries: [
                MenuEntry('Queue Display', Icons.tv_outlined, () => context.go(Routes.display)),
                MenuEntry('Help', Icons.help_outline, () => context.go(Routes.help)),
                // Language and Text size are in the strip under the bar, so the menu does not repeat them.
                if (!languageChoiceShown(context))
                  MenuEntry('Display settings', Icons.text_fields, () => showDisplaySettings(context)),
                MenuEntry('Log out', Icons.logout, () => confirmLogOut(context), apart: true),
              ],
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            // English or Filipino always in view, also after logging in: under the bar when the bar has no room.
            // With the notices on a small phone with large text, this top part takes at most 45% of the height and
            // scrolls by itself, so the page below always keeps room.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * .45),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const LanguageBar(),
                    if (workingOnPaper != null) PatientNoticeBar(workingOnPaper: workingOnPaper!),
                  ],
                ),
              ),
            ),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: navWidth(context, 216),
                          child: ListView(
                            primary: false,
                            padding: const EdgeInsets.fromLTRB(12, 20, 12, 20),
                            children: [
                              for (final (i, item) in _items.indexed)
                                NavTile(item: item, selected: i == index, onTap: () => go(i)),
                              const Divider(height: 33, indent: 12, endIndent: 12),
                              NavTile(
                                item: const NavItem('Queue Display', Icons.tv_outlined, Routes.display),
                                onTap: () => context.go(Routes.display),
                              ),
                              NavTile(
                                item: const NavItem('Help', Icons.help_outline, Routes.help),
                                onTap: () => context.go(Routes.help),
                              ),
                            ],
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: child),
                      ],
                    )
                  : child,
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
              ),
              child: NavigationBar(
                selectedIndex: index < 0 ? 0 : index,
                onDestinationSelected: go,
                destinations: [
                  for (final item in _items)
                    NavigationDestination(icon: Icon(item.icon), label: context.tr(item.label)),
                ],
              ),
            ),
    );
  }
}
