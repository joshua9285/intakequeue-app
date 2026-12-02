import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/theme_mode.dart';
import 'app_logo.dart';

/// Top bar of every public page: logo, then Home, Queue display and the theme.
class PublicBar extends StatelessWidget implements PreferredSizeWidget {
  const PublicBar({super.key, this.onHome});

  /// What Home does when the page is already the home page.
  final VoidCallback? onHome;

  @override
  Size get preferredSize => const Size.fromHeight(68);

  @override
  Widget build(BuildContext context) {
    // Lines up with the page below.
    final double edge = MediaQuery.sizeOf(context).width >= 700 ? 24 : 20;
    final wide = MediaQuery.sizeOf(context).width >= 640;

    Widget item(String label, IconData icon, VoidCallback onPressed) => wide
        ? TextButton(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
            onPressed: onPressed,
            child: Text(label),
          )
        : IconButton(tooltip: label, onPressed: onPressed, icon: Icon(icon));

    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: preferredSize.height,
      titleSpacing: edge,
      title: const AppLogo(),
      actions: [
        item('Home', Icons.home_outlined, onHome ?? () => context.go(Routes.landing)),
        item('Queue Display', Icons.tv_outlined, () => context.go(Routes.display)),
        const ThemeButton(),
        SizedBox(width: edge - 12),
      ],
    );
  }
}
