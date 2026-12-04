import 'package:material_ui/material_ui.dart';

/// How every page arrives: the old page fades to the plain page color, then the new page fades in with a small rise.
///
/// The default on a computer is a zoom, which moves the whole screen. A "fade through" is calmer on the eyes: the two
/// pages are never seen on top of each other, and the small rise still shows that something new came in. Inside the
/// patient and staff sites only the page changes; the menu stays still. People who asked their device for less
/// motion get the page at once.
class GentlePageTransitionsBuilder extends PageTransitionsBuilder {
  const GentlePageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);

  /// First part: the plain page color covers the old page.
  static final _cover = CurveTween(curve: const Interval(0, 0.4, curve: Curves.easeOut));

  /// Second part: the new page appears and rises into place.
  static final _show = CurveTween(curve: const Interval(0.3, 1, curve: Curves.easeOut));
  static final _rise = Tween<Offset>(
    begin: const Offset(0, 10),
    end: Offset.zero,
  ).chain(CurveTween(curve: const Interval(0.3, 1, curve: Curves.easeOutCubic)));

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final rise = animation.drive(_rise);
    return FadeTransition(
      opacity: animation.drive(_cover),
      // A Material, not a plain colored box, so list rows on the page can still draw their tap ripple on it.
      child: Material(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: FadeTransition(
          opacity: animation.drive(_show),
          child: AnimatedBuilder(
            animation: rise,
            builder: (context, child) => Transform.translate(offset: rise.value, child: child),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The same transition on every platform the app can be opened on.
const gentlePageTransitions = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: GentlePageTransitionsBuilder(),
    TargetPlatform.iOS: GentlePageTransitionsBuilder(),
    TargetPlatform.macOS: GentlePageTransitionsBuilder(),
    TargetPlatform.windows: GentlePageTransitionsBuilder(),
    TargetPlatform.linux: GentlePageTransitionsBuilder(),
    TargetPlatform.fuchsia: GentlePageTransitionsBuilder(),
  },
);
