import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Fades a section in and moves it up a little the first time it is scrolled to. It happens once.
/// Sections already on the screen, and people who asked for less motion, see it at once.
/// Screen readers can always read it, even before it is shown.
class LandingReveal extends StatefulWidget {
  const LandingReveal({super.key, required this.child});

  final Widget child;

  @override
  State<LandingReveal> createState() => _LandingRevealState();
}

class _LandingRevealState extends State<LandingReveal> with SingleTickerProviderStateMixin {
  /// How far up the section moves.
  static const _rise = 24.0;

  /// How much of the section must be on the screen before it starts.
  static const _margin = 40.0;

  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutQuart);
  ScrollPosition? _position;
  var _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.sizeOf(context); // Check again when the window is resized.
    if (MediaQuery.disableAnimationsOf(context)) {
      _show(animate: false);
      return;
    }
    if (_shown) return;
    _position?.removeListener(_onScroll);
    _position = Scrollable.of(context).position..addListener(_onScroll);
    // Positions are known only after layout.
    WidgetsBinding.instance.addPostFrameCallback((_) => _check(animate: false));
  }

  void _onScroll() => _check(animate: true);

  void _check({required bool animate}) {
    if (!mounted || _shown) return;
    final box = context.findRenderObject();
    final position = _position;
    if (box == null || position == null || !position.hasContentDimensions) return;
    final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset - position.pixels;
    // The end of the page always counts, so nothing can stay hidden.
    if (top < position.viewportDimension - _margin || position.pixels >= position.maxScrollExtent) {
      _show(animate: animate);
    }
  }

  void _show({required bool animate}) {
    _shown = true;
    _position?.removeListener(_onScroll);
    _position = null;
    if (animate) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    builder: (context, child) => Opacity(
      opacity: _curve.value,
      alwaysIncludeSemantics: true,
      child: Transform.translate(offset: Offset(0, _rise * (1 - _curve.value)), child: child),
    ),
    child: widget.child,
  );
}
