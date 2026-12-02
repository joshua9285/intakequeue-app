import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/theme_mode.dart';
import 'app_logo.dart';

/// Top bar of every public page: logo, then Home, Queue display and the theme.
class PublicBar extends StatelessWidget implements PreferredSizeWidget {
  const PublicBar({super.key, this.color, this.edge = 20, this.onHome});

  final Color? color;

  /// Space at the left and right, to line up with the page.
  final double edge;

  /// What Home does when the page is already the home page.
  final VoidCallback? onHome;

  @override
  Size get preferredSize => const Size.fromHeight(68);

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 640;

    Widget item(String label, IconData icon, VoidCallback onPressed) => wide
        ? TextButton(onPressed: onPressed, child: Text(label))
        : IconButton(tooltip: label, onPressed: onPressed, icon: Icon(icon));

    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: preferredSize.height,
      backgroundColor: color,
      titleSpacing: edge,
      title: const AppLogo(),
      actions: [
        item('Home', Icons.home_outlined, onHome ?? () => context.go(Routes.landing)),
        item('Queue Display', Icons.tv_outlined, () => context.go(Routes.display)),
        const ThemeButton(),
        SizedBox(width: edge > 12 ? edge - 12 : 0),
      ],
    );
  }
}
