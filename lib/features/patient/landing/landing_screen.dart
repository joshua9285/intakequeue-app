import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/language.dart';
import '../../../app/routes.dart';
import '../../../app/theme.dart';
import '../../../core/constants.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../core/widgets/public_bar.dart';
import '../../../data/repositories/help_source.dart';
import '../../display/display_board.dart';
import 'landing_live.dart';
import 'landing_map.dart';
import 'landing_reveal.dart';
import 'landing_visit.dart';
import '../../../core/widgets/paragraph.dart';

/// Public landing page (Fig. 1). Owner: Jane Arianne A. Gaela.
/// First screen: the way in for patients and for staff, beside the numbers being served right now.
/// Below it: the visit, the barangays, what each side can do, and help for people without a phone.
class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key, required this.display, this.hours});

  /// The same numbers as the queue display: no names.
  final DisplaySource display;

  /// Opening hours, so "Now serving" can say when the RHU is closed.
  final HelpSource? hours;

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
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
      appBar: const PublicBar(onLanding: true),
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
          // What a patient needs first (the way in, how a visit goes, their questions, their barangay), then how
          // the system works for patients and staff.
          children: [
            _Band(
              color: hero,
              padding: const EdgeInsets.only(top: 32, bottom: 40),
              child: _Hero(display: widget.display, hours: widget.hours),
            ),
            const _Band(child: LandingReveal(child: LandingVisit())),
            _Band(
              color: scheme.surfaceContainer,
              child: const LandingReveal(child: _Help()),
            ),
            const _Band(child: LandingReveal(child: LandingMap())),
            _Band(
              color: scheme.surfaceContainer,
              child: const LandingReveal(child: _TwoSides()),
            ),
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
  const _Hero({required this.display, this.hours});

  final DisplaySource display;
  final HelpSource? hours;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final wide = size.width >= 1000;
    // On a narrow phone each button takes the whole width.
    final stack = size.width < 480;
    final outlined = OutlinedButton.styleFrom(
      foregroundColor: scheme.onSurface,
      side: BorderSide(color: scheme.onSurface, width: 1.5),
    );

    // Patients and staff go in through different doors, so each has its own labelled group.
    final patients = _Door(
      icon: Icons.person_outline,
      title: 'For patients',
      detail: 'Log in to book a visit and follow your queue number.',
      stack: stack,
      buttons: [
        FilledButton.icon(
          onPressed: () => context.go(Routes.login),
          icon: const Icon(Icons.login),
          label: Text(context.tr('Patient log in')),
        ),
        OutlinedButton.icon(
          style: outlined,
          onPressed: () => context.go(Routes.register),
          icon: const Icon(Icons.person_add_alt_outlined),
          label: Text(context.tr('Create patient account')),
        ),
      ],
    );
    // Staff have their own way in, kept small so the patient buttons are the ones that stand out.
    final staff = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        Paragraph(context.tr('For RHU staff'), style: text.bodyLarge),
        TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: scheme.onSurface,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: () => context.go(Routes.staffLogin),
          icon: const Icon(Icons.badge_outlined),
          label: Text(context.tr('Admin and staff log in')),
        ),
      ],
    );

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          // Shrinks rather than breaking into more lines.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              context.tr('Know your place\nin line.'),
              style: text.displayLarge?.copyWith(
                fontSize: wide ? (size.width * 0.058).clamp(56.0, 112.0) : 44.0,
                height: 1.0,
                letterSpacing: -1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Paragraph(
            context.tr(
              'Book a visit and follow your queue number online. '
              'No phone? Register at the RHU desk and watch the queue display.',
            ),
            style: text.bodyLarge?.copyWith(fontSize: wide ? 19 : 17),
          ),
        ),
        const SizedBox(height: 28),
        patients,
        const SizedBox(height: 24),
        staff,
      ],
    );
    final live = LandingLive(source: display, hours: hours);

    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [words, const SizedBox(height: 32), live],
      );
    }
    return Row(
      children: [
        Expanded(flex: 11, child: words),
        const SizedBox(width: 48),
        Expanded(
          flex: 10,
          child: Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: live),
          ),
        ),
      ],
    );
  }
}

/// One way in: who it is for, one line about it, and its buttons.
class _Door extends StatelessWidget {
  const _Door({
    required this.icon,
    required this.title,
    required this.detail,
    required this.buttons,
    required this.stack,
  });

  final IconData icon;
  final String title, detail;
  final List<Widget> buttons;
  final bool stack;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22),
              const SizedBox(width: 8),
              Flexible(child: Text(context.tr(title), style: text.titleMedium)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Paragraph(context.tr(detail), style: text.bodyMedium),
        const SizedBox(height: 12),
        if (stack)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(height: 12), b],
            ],
          )
        else
          Wrap(spacing: 12, runSpacing: 12, children: buttons),
      ],
    );
  }
}

/// The two modules and the two sites in one system (Objectives 1 to 3). Each side carries its own name, icon and
/// who may use it, the same icons as the two ways in at the top, so the patient site and the admin and staff site
/// read as separate doors to one set of records.
class _TwoSides extends StatelessWidget {
  const _TwoSides();

  static const _patient = (Icons.person_outline, 'Patient site', 'Log in with a patient account.');
  static const _staff = (
    Icons.badge_outlined,
    'Admin and staff site',
    'For RHU staff, after an admin approves the account.',
  );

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
    final line = Divider(color: scheme.outlineVariant, height: 1, thickness: 1);
    final soft = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);

    /// A side's icon and name; with [who] under it in the heading row of the wide table.
    Widget sideName((IconData, String, String) side, {required TextStyle? style, bool who = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: who,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(side.$1, size: 22, color: scheme.secondary)),
              const SizedBox(width: 8),
              Flexible(child: Text(context.tr(side.$2), style: style?.copyWith(color: scheme.secondary))),
            ],
          ),
        ),
        if (who) ...[const SizedBox(height: 4), Text(context.tr(side.$3), style: soft)],
      ],
    );
    Widget columns(Widget a, Widget b, Widget c) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 4, child: a),
        const SizedBox(width: 32),
        Expanded(flex: 4, child: b),
        const SizedBox(width: 32),
        Expanded(flex: 4, child: c),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('One system, two sides'), style: text.headlineLarge),
        const SizedBox(height: 12),
        Paragraph(context.tr('Patients and staff work from the same records, so both sides agree.'), style: text.bodyLarge),
        const SizedBox(height: 24),
        if (wide) ...[
          // A table: the modules down the side, one column per site.
          columns(
            const SizedBox(),
            sideName(_patient, style: text.titleLarge, who: true),
            sideName(_staff, style: text.titleLarge, who: true),
          ),
          const SizedBox(height: 16),
          for (final (name, patient, staff) in _rows) ...[
            line,
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: columns(
                Text(context.tr(name), style: text.titleLarge),
                Paragraph(context.tr(patient), style: text.bodyLarge),
                Paragraph(context.tr(staff), style: text.bodyLarge),
              ),
            ),
          ],
        ] else
          // On a phone, one site after the other, each named once with what it does in each module.
          for (final (i, side) in [_patient, _staff].indexed) ...[
            if (i > 0) const SizedBox(height: 28),
            sideName(side, style: text.titleLarge, who: true),
            for (final row in _rows) ...[
              const SizedBox(height: 14),
              line,
              const SizedBox(height: 14),
              Text(context.tr(row.$1), style: text.titleMedium),
              const SizedBox(height: 2),
              Paragraph(context.tr(i == 0 ? row.$2 : row.$3), style: text.bodyLarge),
            ],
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
        const SizedBox(height: 12),
        // The queue display is already linked from the live card above and the footer, so this column only
        // points to the longer answers.
        TextButton(
          // No side padding, so the link starts on the same line as the heading above it.
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: () => context.go(Routes.help),
          child: Text(context.tr('More help: booking, queue numbers, privacy')),
        ),
      ],
    );
    final list = Column(
      children: [
        for (final (question, answer) in _questions)
          ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
            expandedAlignment: Alignment.centerLeft,
            shape: const Border(),
            title: Text(context.tr(question), style: text.titleLarge),
            children: [Paragraph(context.tr(answer), style: text.bodyLarge)],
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

/// The end of the page: who runs the system, the ways in, and the privacy line.
/// Always drawn in the dark colors, so the logo and the links keep their contrast in light mode too.
class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Theme(
      data: AppTheme.dark,
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme;
          final soft = text.bodyMedium?.copyWith(color: Palette.mist);
          final about = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppLogo(),
              const SizedBox(height: 16),
              Text(context.tr(AppText.fullTitle), style: text.titleMedium),
              const SizedBox(height: 6),
              Text(context.tr(AppText.siteName), style: soft),
            ],
          );
          final accounts = _FooterLinks('Accounts', [
            ('Patient log in', Routes.login),
            ('Create patient account', Routes.register),
            ('Forgot password?', Routes.forgotPassword),
            ('Admin and staff log in', Routes.staffLogin),
          ]);
          const atRhu = _FooterLinks('At the RHU', [('Queue Display', Routes.display), ('Help', Routes.help)]);
          final notes = [
            'Undergraduate thesis prototype for pilot testing, Southern Luzon State University, College of Engineering.',
            'Patient information is protected under the Data Privacy Act of 2012 (RA 10173).',
          ];
          return _Band(
            color: Palette.headerDark,
            // Room at the bottom so the back to top button does not cover the words.
            padding: const EdgeInsets.only(top: 48, bottom: 72),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: about),
                      const SizedBox(width: 48),
                      Expanded(flex: 3, child: accounts),
                      const SizedBox(width: 32),
                      const Expanded(flex: 2, child: atRhu),
                    ],
                  )
                else ...[
                  about,
                  const SizedBox(height: 28),
                  accounts,
                  const SizedBox(height: 20),
                  atRhu,
                ],
                const SizedBox(height: 32),
                Divider(height: 1, thickness: 1, color: Theme.of(context).colorScheme.outlineVariant),
                const SizedBox(height: 20),
                for (final line in notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Paragraph(context.tr(line), style: text.bodySmall?.copyWith(color: Palette.mist)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A heading and its links in the footer.
class _FooterLinks extends StatelessWidget {
  const _FooterLinks(this.title, this.links);

  final String title;
  final List<(String, String)> links;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(context.tr(title), style: text.titleSmall)),
        const SizedBox(height: 4),
        for (final (label, route) in links)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Palette.mist,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 44),
              alignment: Alignment.centerLeft,
              textStyle: text.bodyLarge,
            ),
            onPressed: () => context.go(route),
            child: Text(context.tr(label)),
          ),
      ],
    );
  }
}
