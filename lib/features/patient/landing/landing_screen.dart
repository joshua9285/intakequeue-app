import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/constants.dart';
import '../../../core/widgets/public_bar.dart';
import 'landing_map.dart';
import 'landing_reveal.dart';
import 'landing_visit.dart';

/// Public landing page (Fig. 1). Owner: Jane Arianne A. Gaela.
/// First screen: the choice between the patient site and the admin and staff site.
/// Below it: the visit, what each side can do, and help for people without a phone.
class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  final _side = ValueNotifier<LandingSide?>(null);
  final _scroll = ScrollController();

  /// Whether the page is scrolled far enough for the back to top button.
  var _far = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _side.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final far = _scroll.offset > _scroll.position.viewportDimension * 0.8;
    if (far != _far) setState(() => _far = far);
  }

  void _toTop() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeOutQuart);
    }
  }

  /// The button goes away at the top, so the keyboard starts again from the first link.
  void _backToTop() {
    FocusManager.instance.primaryFocus?.unfocus();
    _toTop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hero = scheme.brightness == Brightness.dark ? Palette.night : Palette.line;
    return Scaffold(
      appBar: PublicBar(onHome: _toTop),
      floatingActionButtonAnimator: MediaQuery.disableAnimationsOf(context)
          ? FloatingActionButtonAnimator.noAnimation
          : null,
      floatingActionButton: _far
          ? FloatingActionButton.small(
              heroTag: null,
              tooltip: context.tr('Back to top'),
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              onPressed: _backToTop,
              child: const Icon(Icons.arrow_upward),
            )
          : null,
      body: SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Band(
              color: hero,
              padding: const EdgeInsets.only(top: 20, bottom: 24),
              child: _Hero(side: _side),
            ),
            const _Band(child: LandingReveal(child: LandingVisit())),
            _Band(
              color: scheme.surfaceContainer,
              child: const LandingReveal(child: _TwoSides()),
            ),
            const _Band(child: LandingReveal(child: _Help())),
            const _Footer(),
          ],
        ),
      ),
    );
  }
}

/// Side space, the same as on the queue display. The content uses the rest of the width.
double _gutter(BuildContext context) => MediaQuery.sizeOf(context).width >= 700 ? 24 : 20;

/// A full-width strip.
class _Band extends StatelessWidget {
  const _Band({required this.child, this.color, this.padding});

  final Widget child;
  final Color? color;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final y = (MediaQuery.sizeOf(context).width * 0.05).clamp(40.0, 72.0);
    return ColoredBox(
      color: color ?? Colors.transparent,
      child: Padding(
        padding: (padding ?? EdgeInsets.symmetric(vertical: y)).add(EdgeInsets.symmetric(horizontal: _gutter(context))),
        child: child,
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.side});

  final ValueNotifier<LandingSide?> side;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final wide = size.width >= 1000;

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr(AppText.siteName),
          style: text.titleMedium?.copyWith(color: scheme.secondary, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Semantics(
          header: true,
          // Shrinks rather than breaking into more lines.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              context.tr('Know your place\nin line.'),
              style: text.displayLarge?.copyWith(
                fontSize: wide ? (size.width * 0.06).clamp(56.0, 132.0) : 42.0,
                height: 1.0,
                letterSpacing: -1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          context.tr('Book a visit and follow your queue number online. '
          'No phone? Register at the RHU desk and watch the queue display.'),
          textAlign: TextAlign.justify,
          style: text.bodyLarge?.copyWith(fontSize: wide ? (size.width * 0.013).clamp(17.0, 24.0) : 17),
        ),
      ],
    );

    final patient = _Door(
      side: LandingSide.patient,
      hovered: side,
      title: context.tr('Patient'),
      description: 'Book a visit, get a queue number and follow it.',
      icon: Icons.person_outline,
      background: Palette.teal,
      foreground: Colors.white,
      button: Colors.white,
      onButton: Palette.ink,
      enterLabel: 'Enter as patient',
      enter: Routes.login,
      createLabel: 'Create patient account',
      create: Routes.register,
    );
    final staff = _Door(
      side: LandingSide.staff,
      hovered: side,
      title: context.tr('Admin / Staff'),
      description: 'Run the queue and view the barangay map. Authorized RHU personnel only.',
      icon: Icons.badge_outlined,
      background: Palette.ink,
      foreground: Palette.mist,
      button: Palette.sky,
      onButton: Palette.night,
      enterLabel: 'Enter as admin or staff',
      enter: Routes.staffLogin,
      createLabel: 'Create staff account',
      create: Routes.staffRegister,
    );

    final choose = Semantics(
      header: true,
      child: Text(context.tr('Choose how you will use IntakeQueue'), style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
    );

    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          words,
          const SizedBox(height: 24),
          choose,
          const SizedBox(height: 12),
          // Two doors side by side on tablets, one above the other on phones.
          if (size.width >= 680)
            _Doors(patient: patient, staff: staff)
          else ...[
            patient,
            const SizedBox(height: 12),
            staff,
          ],
          const SizedBox(height: 32),
          LandingMap(side: side),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(flex: 10, child: words),
            const SizedBox(width: 48),
            Expanded(
              flex: 11,
              child: LandingMap(
                side: side,
                height: (size.height - (size.width >= 1200 ? 396 : 472)).clamp(190.0, 1000.0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        choose,
        const SizedBox(height: 12),
        _Doors(patient: patient, staff: staff),
      ],
    );
  }
}

class _Doors extends StatelessWidget {
  const _Doors({required this.patient, required this.staff});

  final Widget patient, staff;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: patient),
        const SizedBox(width: 16),
        Expanded(child: staff),
      ],
    ),
  );
}

/// One of the two ways into the system.
class _Door extends StatelessWidget {
  const _Door({
    required this.side,
    required this.hovered,
    required this.title,
    required this.description,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.button,
    required this.onButton,
    required this.enterLabel,
    required this.enter,
    required this.createLabel,
    required this.create,
  });

  final LandingSide side;
  final ValueNotifier<LandingSide?> hovered;
  final String title, description, enterLabel, enter, createLabel, create;
  final IconData icon;
  final Color background, foreground, button, onButton;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final still = MediaQuery.disableAnimationsOf(context);
    // White focus ring: the normal one is hard to see on these colours.
    final focus = WidgetStateProperty.resolveWith<BorderSide?>(
      (s) => s.contains(WidgetState.focused) ? BorderSide(color: foreground, width: 3) : null,
    );
    // On wide screens the buttons sit beside the words and fill the door.
    // Larger text needs the stacked layout too, or the buttons run out of the door (WCAG 1.4.4).
    final beside = MediaQuery.sizeOf(context).width >= 1200 && MediaQuery.textScalerOf(context).scale(16) <= 20;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ExcludeSemantics(child: Icon(icon, color: foreground, size: 30)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(context.tr(title), style: text.headlineMedium?.copyWith(color: foreground)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          context.tr(description),
          textAlign: TextAlign.justify,
          style: text.bodyLarge?.copyWith(color: foreground),
        ),
      ],
    );
    final buttons = [
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: button, foregroundColor: onButton).copyWith(side: focus),
        onPressed: () => context.go(enter),
        child: Text(context.tr(enterLabel)),
      ),
      TextButton(
        style: TextButton.styleFrom(
          foregroundColor: foreground,
          padding: const EdgeInsets.symmetric(horizontal: 2),
        ).copyWith(side: focus),
        onPressed: () => context.go(create),
        child: Text(
          context.tr(createLabel),
          style: TextStyle(decoration: TextDecoration.underline, decorationColor: foreground),
        ),
      ),
    ];
    final actions = beside
        ? Column(mainAxisSize: MainAxisSize.min, children: buttons)
        : Wrap(spacing: 24, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: buttons);
    return MouseRegion(
      onEnter: (_) => hovered.value = side,
      onExit: (_) => hovered.value = null,
      child: ValueListenableBuilder(
        valueListenable: hovered,
        builder: (context, now, child) => AnimatedSlide(
          duration: Duration(milliseconds: still ? 0 : 220),
          curve: Curves.easeOutQuart,
          offset: Offset(0, now == side && !still ? -0.025 : 0),
          child: child,
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(18),
            border: dark ? Border.all(color: Palette.sky.withValues(alpha: 0.5)) : null,
          ),
          child: beside
              ? Row(
                  children: [
                    Expanded(child: words),
                    const SizedBox(width: 24),
                    // Longer words (Filipino) wrap inside the buttons instead of pushing the words out of the door.
                    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 230), child: actions),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [words, const SizedBox(height: 14), actions],
                ),
        ),
      ),
    );
  }
}

/// The two modules and the two sites in one system (Objectives 1 to 3).
class _TwoSides extends StatelessWidget {
  const _TwoSides();

  static const _rows = [
    (
      'Queue management',
      'See your own queue number and your place in line.',
      'Check in patients, call the next number, recall, skip or transfer.',
    ),
    (
      'Barangay health service map',
      'Give your barangay once, when you register.',
      'View patients by barangay and by the health service they availed.',
    ),
    ('Records', 'Keep basic information for you and your family.', 'Open only the records your role allows.'),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final bold = text.bodyLarge?.copyWith(fontWeight: FontWeight.w700, color: scheme.secondary);

    Widget side(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr(label), style: bold),
        Text(context.tr(value), textAlign: TextAlign.justify, style: text.bodyLarge),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('One system, two sides'), style: text.headlineLarge),
        const SizedBox(height: 12),
        Text(
          context.tr('Patients and staff work from the same records, so both sides agree.'),
          textAlign: TextAlign.justify,
          style: text.bodyLarge,
        ),
        const SizedBox(height: 24),
        for (final (name, patient, staff) in _rows) ...[
          Divider(color: scheme.outlineVariant, height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 4, child: Text(context.tr(name), style: text.headlineSmall)),
                      Expanded(flex: 4, child: side('Patient', patient)),
                      const SizedBox(width: 32),
                      Expanded(flex: 4, child: side('Admin / Staff', staff)),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr(name), style: text.headlineSmall),
                      const SizedBox(height: 10),
                      side('Patient', patient),
                      const SizedBox(height: 10),
                      side('Admin / Staff', staff),
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}

class _Help extends StatelessWidget {
  const _Help();

  static const _questions = [
    (
      'What if I have no phone or account?',
      'Go to the RHU desk. Staff will register you and give you a queue number. '
          'Watch for it on the queue display.',
    ),
    ('Will other people see my name?', 'No. The queue display shows queue numbers and stations only.'),
    ('What happens to my information?', AppText.consentNotice),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('Questions before you start'), style: text.headlineLarge),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => context.go(Routes.display),
          icon: const Icon(Icons.tv_outlined),
          label: Text(context.tr('Open the queue display')),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => context.go(Routes.help),
          child: Text(context.tr('More help: booking, queue numbers, privacy')),
        ),
      ],
    );
    final list = Column(
      children: [
        for (final (question, answer) in _questions)
          ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
            expandedAlignment: Alignment.centerLeft,
            shape: const Border(),
            title: Text(context.tr(question), style: text.titleLarge),
            children: [Text(context.tr(answer), textAlign: TextAlign.justify, style: text.bodyLarge)],
          ),
      ],
    );
    return wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 4, child: heading),
              const SizedBox(width: 48),
              Expanded(
                flex: 7,
                child: Material(type: MaterialType.transparency, child: list),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: 16),
              Material(type: MaterialType.transparency, child: list),
            ],
          );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  static const _lines = [
    AppText.fullTitle,
    'Undergraduate thesis prototype for pilot testing, Southern Luzon State University, College of Engineering.',
    'Patient information is protected under the Data Privacy Act of 2012 (RA 10173).',
  ];

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: Palette.mist);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return _Band(
      color: Theme.of(context).brightness == Brightness.dark ? Palette.headerDark : Palette.ink,
      // Room at the bottom so the back to top button does not cover the words.
      padding: const EdgeInsets.only(top: 32, bottom: 80),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, line) in _lines.indexed) ...[
                  if (i > 0) const SizedBox(width: 48),
                  Expanded(
                    child: Text(context.tr(line), textAlign: TextAlign.justify, style: style),
                  ),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in _lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(context.tr(line), textAlign: TextAlign.justify, style: style),
                  ),
              ],
            ),
    );
  }
}
