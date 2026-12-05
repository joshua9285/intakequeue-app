import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/language.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../constants.dart';
import '../luisiana_shapes.dart';
import 'language_bar.dart';
import 'public_bar.dart';

/// The two sites, in the colours of their doors on the landing page.
enum AuthSide {
  patient(
    color: Palette.teal,
    land: Color(0xFF276F84),
    label: 'Patient',
    headline: 'Book a visit.\nFollow your number.',
    steps: ['Privacy notice', 'Your login', 'Basic information'],
    otherLabel: 'RHU personnel? Go to admin or staff',
    otherRoute: Routes.staffLogin,
  ),
  staff(
    color: Palette.ink,
    land: Color(0xFF15303A),
    label: 'Admin / Staff',
    headline: 'Run the queue.\nSee every barangay.',
    steps: ['Your account', 'Admin approval', 'Log in and start'],
    otherLabel: 'Here for a visit? Go to patient',
    otherRoute: Routes.login,
  );

  const AuthSide({
    required this.color,
    required this.land,
    required this.label,
    required this.headline,
    required this.steps,
    required this.otherLabel,
    required this.otherRoute,
  });

  final Color color, land;
  final String label, headline, otherLabel, otherRoute;

  /// The steps of creating an account.
  final List<String> steps;
}

/// Page of every login and create-account screen: the site's colour panel beside the form,
/// or above it on phones and tablets.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.side,
    required this.title,
    required this.subtitle,
    required this.children,
    this.step,
    this.showOther = true,
    this.formWidth = 600,
  });

  final AuthSide side;
  final String title, subtitle;
  final List<Widget> children;

  /// Current step of creating an account, from 0; null on log in.
  final int? step;

  /// Whether to offer the way to the other site.
  final bool showOther;

  final double formWidth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final panel = _Panel(side: side, step: step, showOther: showOther, wide: wide);
    final form = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: formWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(context.tr(title), style: text.headlineLarge)),
            const SizedBox(height: 8),
            Text(context.tr(subtitle), style: text.bodyLarge),
            const SizedBox(height: 24),
            ...children,
            // On a phone the way to the other site is here, after this site's own buttons.
            if (showOther && !wide) ...[
              const SizedBox(height: 24),
              Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => context.go(side.otherRoute),
                child: Text(context.tr(side.otherLabel)),
              ),
            ],
          ],
        ),
      ),
    );
    return Scaffold(
      // This page is already a way in, so the bar has no log in button of its own.
      appBar: const PublicBar(logIn: false),
      body: wide
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Only between this layout's width and the top bar's: there the bar still shows Menu.
                const LanguageBar(),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: panel),
                      Expanded(
                        flex: 6,
                        child: _Fill(padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28), child: form),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const LanguageBar(),
                  panel,
                  Padding(padding: const EdgeInsets.fromLTRB(20, 24, 20, 40), child: form),
                ],
              ),
            ),
    );
  }
}

/// Fills the height, and scrolls when the content is taller.
class _Fill extends StatelessWidget {
  const _Fill({required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - padding.vertical)),
        child: child,
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.side, required this.step, required this.showOther, required this.wide});

  final AuthSide side;
  final int? step;
  final bool showOther, wide;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const white = Colors.white;
    final width = MediaQuery.sizeOf(context).width;
    final steps = side.steps;

    // On a phone the form comes first: one line says which step, and the way to the other site is under the
    // form (AuthPage), so the main button stays on the first screen. On log in there is no step, and the title
    // already says which site, so the line is left out to give the form more of the screen.
    if (!wide) {
      if (step == null) return const SizedBox.shrink();
      final line =
          '${context.tr(side.label)} · ${context.tr('Step {number} of {total}: {name}', {'number': step! + 1, 'total': steps.length, 'name': context.tr(steps[step!])})}';
      return ClipRect(
        child: CustomPaint(
          painter: _LandPainter(side),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Text(line, style: text.bodyLarge?.copyWith(color: white, fontWeight: FontWeight.w700)),
          ),
        ),
      );
    }

    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${context.tr(side.label)} · ${context.tr(AppText.siteName)}',
          style: text.titleMedium?.copyWith(color: white, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(
          context.tr(side.headline),
          style: text.displayMedium?.copyWith(
            color: white,
            fontSize: (width * 0.036).clamp(30.0, 66.0),
            height: 1.05,
            letterSpacing: -1,
          ),
        ),
      ],
    );
    final bottom = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (step != null)
          for (final (i, name) in steps.indexed) _StepRow(number: i + 1, name: context.tr(name), state: i.compareTo(step!)),
        if (showOther)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: white, padding: const EdgeInsets.symmetric(horizontal: 2))
                .copyWith(
                  // White focus ring: the normal one is hard to see on these colours.
                  side: WidgetStateProperty.resolveWith(
                    (s) => s.contains(WidgetState.focused) ? const BorderSide(color: white, width: 3) : null,
                  ),
                ),
            onPressed: () => context.go(side.otherRoute),
            child: Text(
              context.tr(side.otherLabel),
              style: const TextStyle(decoration: TextDecoration.underline, decorationColor: white),
            ),
          ),
      ],
    );

    return ClipRect(
      child: CustomPaint(
        painter: _LandPainter(side),
        child: _Fill(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 28),
          child: IntrinsicHeight(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [top, const SizedBox(height: 32), bottom],
            ),
          ),
        ),
      ),
    );
  }
}

/// One step of creating an account, drawn like the stations on the landing page.
class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.name, required this.state});

  final int number;
  final String name;

  /// Below 0 is done, 0 is now, above 0 is next.
  final int state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final filled = state <= 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? Palette.mist : null,
              border: Border.all(color: Palette.mist, width: 2),
            ),
            child: state < 0
                ? Icon(Icons.check, color: Palette.ink, semanticLabel: context.tr('Done'))
                : Text(
                    '$number',
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: filled ? Palette.ink : Colors.white,
                    ),
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              context.tr(state == 0 ? '$name · now' : name),
              style: text.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: state == 0 ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The map of Luisiana, darker than the panel so white text stays readable on it.
class _LandPainter extends CustomPainter {
  const _LandPainter(this.side);

  final AuthSide side;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = side.color);
    final scale = math.max(size.width * 1.02 / luisianaWidth, size.height * 0.62 / luisianaHeight);
    canvas
      ..translate((size.width - luisianaWidth * scale) / 2, (size.height - luisianaHeight * scale) * 0.55)
      ..scale(scale);
    final land = Paint()..color = side.land;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / scale
      ..color = side.color;
    for (final b in luisianaBarangays) {
      final path = Path()..moveTo(b.points[0], b.points[1]);
      for (var i = 2; i < b.points.length; i += 2) {
        path.lineTo(b.points[i], b.points[i + 1]);
      }
      path.close();
      canvas
        ..drawPath(path, land)
        ..drawPath(path, edge);
    }
  }

  @override
  bool shouldRepaint(_LandPainter old) => old.side != side;
}

/// Two fields side by side when there is room, otherwise one above the other.
class FieldPair extends StatelessWidget {
  const FieldPair(this.first, this.second, {super.key});

  final Widget first, second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxWidth >= 560
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: first),
              const SizedBox(width: 16),
              Expanded(child: second),
            ],
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [first, second]),
  );
}
