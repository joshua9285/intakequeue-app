import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';

/// The staff door of the landing page: an ink panel (with a sky edge in dark mode) whose
/// contents use the dark theme, so buttons are sky with night text, as on the landing page.
/// Used for the one big moment of a screen: the number being served, or a number just given.
class DoorPanel extends StatelessWidget {
  const DoorPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Theme(
      data: AppTheme.dark,
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 22),
        decoration: BoxDecoration(
          color: Palette.ink,
          borderRadius: BorderRadius.circular(18),
          // In dark mode the cards are dark too, so a full sky edge keeps this the one big moment.
          border: dark ? Border.all(color: Palette.sky, width: 2) : null,
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Palette.mist),
          child: child,
        ),
      ),
    );
  }
}
