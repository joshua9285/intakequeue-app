import 'package:material_ui/material_ui.dart';

import 'page_transition.dart';

/// The team palette. Screens should read colours from `Theme.of(context).colorScheme`.
abstract final class Palette {
  static const mist = Color(0xFFF5F7F8);
  static const line = Color(0xFFD7E0E4);
  static const sky = Color(0xFF7FBAC6);
  static const teal = Color(0xFF2E7E95);
  static const ink = Color(0xFF1B3A44);

  /// Cards, menus and dialogs in light mode: white with a trace of [teal], so they belong to the page.
  static const paper = Color(0xFFFBFDFD);

  /// Teal made a little darker: small text on [mist] needs 4.5:1 and [teal] gives 4.3:1.
  static const tealText = Color(0xFF236377);

  /// [ink] made darker, for the dark page and the dark card.
  static const night = Color(0xFF0F2229);
  static const nightCard = Color(0xFF163039);

  /// Headers: a bit darker than the page, [line] in light mode and [night] in dark mode.
  static const headerLight = Color(0xFFC6D3D9);
  static const headerDark = Color(0xFF0A181E);
}

/// IntakeQueue look: Material 3, the team palette in light and dark, large readable type.
class AppTheme {
  const AppTheme._();

  static const displayFont = 'Familjen';

  static final light = _build(
    ColorScheme.fromSeed(seedColor: Palette.teal).copyWith(
      primary: Palette.teal,
      onPrimary: Colors.white,
      primaryContainer: Palette.line,
      onPrimaryContainer: Palette.ink,
      secondary: Palette.tealText,
      onSecondary: Colors.white,
      secondaryContainer: Palette.line,
      onSecondaryContainer: Palette.ink,
      surface: Palette.mist,
      onSurface: Palette.ink,
      onSurfaceVariant: const Color(0xFF3F5B65),
      surfaceContainerLowest: Palette.paper,
      surfaceContainerLow: Palette.paper,
      surfaceContainer: const Color(0xFFECF1F3),
      surfaceContainerHigh: const Color(0xFFE5ECEF),
      surfaceContainerHighest: Palette.line,
      outline: const Color(0xFF5E7C87),
      outlineVariant: Palette.line,
      inverseSurface: Palette.ink,
      onInverseSurface: Palette.mist,
    ),
  );

  static final dark = _build(
    ColorScheme.fromSeed(seedColor: Palette.teal, brightness: Brightness.dark).copyWith(
      primary: Palette.sky,
      onPrimary: Palette.night,
      primaryContainer: const Color(0xFF24505E),
      onPrimaryContainer: Palette.mist,
      secondary: Palette.sky,
      onSecondary: Palette.night,
      secondaryContainer: const Color(0xFF24505E),
      onSecondaryContainer: Palette.mist,
      surface: Palette.night,
      onSurface: Palette.mist,
      onSurfaceVariant: const Color(0xFFB9CBD2),
      surfaceContainerLowest: Palette.night,
      surfaceContainerLow: Palette.nightCard,
      surfaceContainer: Palette.nightCard,
      surfaceContainerHigh: Palette.ink,
      surfaceContainerHighest: const Color(0xFF244752),
      outline: const Color(0xFF7F9AA4),
      outlineVariant: const Color(0xFF2B4C57),
      inverseSurface: Palette.line,
      onInverseSurface: Palette.ink,
    ),
  );

  /// For the public display: very large numbers, readable from across the room. Dark by default (a TV in a
  /// waiting area); light when the person chooses light mode with the sun or moon button.
  static ThemeData get display => displayFor(Brightness.dark);

  /// For a button that removes or stops something: the error colour, never the main button colour.
  static ButtonStyle danger(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return OutlinedButton.styleFrom(foregroundColor: error, side: BorderSide(color: error, width: 1.5));
  }

  static ThemeData displayFor(Brightness brightness) {
    final base = brightness == Brightness.dark ? dark : light;
    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        displayLarge: base.textTheme.displayLarge?.copyWith(fontSize: 120, fontWeight: FontWeight.w700, height: 1),
        displayMedium: base.textTheme.displayMedium?.copyWith(fontSize: 64, fontWeight: FontWeight.w700),
      ),
    );
  }

  static ThemeData _build(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Atkinson');
    TextStyle? head(TextStyle? s) => s?.copyWith(
      fontFamily: displayFont,
      fontWeight: FontWeight.w700,
      fontVariations: const [FontVariation.weight(700)],
      letterSpacing: -0.3,
    );
    final t = base.textTheme;
    const button = TextStyle(fontFamily: 'Atkinson', fontSize: 17, fontWeight: FontWeight.w700);
    final body = TextStyle(fontFamily: 'Atkinson', fontSize: 16, height: 1.5, color: scheme.onSurface);
    final popup = scheme.surfaceContainerLow;
    final popupEdge = BorderSide(color: scheme.primary.withValues(alpha: 0.6));
    final popupShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: popupEdge);
    // Pop-up panels share one look: themed surface, teal edge, soft tint on the pointed row.
    final menu = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(popup),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: WidgetStatePropertyAll(Palette.night.withValues(alpha: 0.4)),
      elevation: const WidgetStatePropertyAll(8),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 8)),
      shape: WidgetStatePropertyAll(popupShape),
    );
    // Where the keyboard is: a thick dark (or light) ring, clear on every button.
    WidgetStateProperty<BorderSide?> focusRing(BorderSide? rest) => WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.focused) ? BorderSide(color: scheme.onSurface, width: 3) : rest,
    );
    const buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10)));
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      // A calm fade between pages instead of the default zoom (page_transition.dart).
      pageTransitionsTheme: gentlePageTransitions,
      visualDensity: VisualDensity.standard,
      textTheme: t.copyWith(
        displayLarge: head(t.displayLarge),
        displayMedium: head(t.displayMedium),
        displaySmall: head(t.displaySmall),
        headlineLarge: head(t.headlineLarge),
        headlineMedium: head(t.headlineMedium),
        headlineSmall: head(t.headlineSmall),
        // Section and card titles: one size each, in the heading font.
        titleLarge: head(t.titleLarge)?.copyWith(fontSize: 22, height: 1.25),
        titleMedium: t.titleMedium?.copyWith(fontSize: 18, height: 1.35, letterSpacing: 0, fontWeight: FontWeight.w700),
        titleSmall: t.titleSmall?.copyWith(fontSize: 16, height: 1.4, letterSpacing: 0, fontWeight: FontWeight.w700),
        bodyLarge: t.bodyLarge?.copyWith(fontSize: 17, height: 1.5, letterSpacing: 0),
        bodyMedium: t.bodyMedium?.copyWith(fontSize: 16, height: 1.5, letterSpacing: 0),
        // The smallest text in the app: 15, for notes under a title.
        bodySmall: t.bodySmall?.copyWith(fontSize: 15, height: 1.45, letterSpacing: 0),
        labelLarge: t.labelLarge?.copyWith(fontSize: 16, letterSpacing: 0),
        labelMedium: t.labelMedium?.copyWith(fontSize: 15, letterSpacing: 0),
        labelSmall: t.labelSmall?.copyWith(fontSize: 15, letterSpacing: 0),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? Palette.headerDark : Palette.headerLight,
        foregroundColor: scheme.onSurface,
        iconTheme: IconThemeData(color: scheme.onSurface),
        actionsIconTheme: IconThemeData(color: scheme.onSurface),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: head(TextStyle(fontSize: 20, color: scheme.onSurface)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      chipTheme: ChipThemeData(
        labelStyle: TextStyle(fontFamily: 'Atkinson', fontSize: 16, color: scheme.onSurface),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        backgroundColor: scheme.surfaceContainerLow,
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 26,
            color: s.contains(WidgetState.selected) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontFamily: 'Atkinson',
            fontSize: 14,
            height: 1.2,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
            color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
      canvasColor: popup,
      hoverColor: scheme.primary.withValues(alpha: 0.14),
      highlightColor: scheme.primary.withValues(alpha: 0.18),
      focusColor: scheme.primary.withValues(alpha: 0.2),
      inputDecorationTheme: InputDecorationTheme(
        // Notes and errors under a field wrap instead of ending in "...": Filipino and large text need the room.
        helperMaxLines: 4,
        errorMaxLines: 4,
        filled: true,
        fillColor: popup,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.outline),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(textStyle: body, menuStyle: menu),
      menuTheme: MenuThemeData(style: menu),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
          textStyle: WidgetStatePropertyAll(body),
          foregroundColor: WidgetStatePropertyAll(scheme.onSurface),
          overlayColor: WidgetStatePropertyAll(scheme.primary.withValues(alpha: 0.18)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: popup,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: popupShape,
        labelTextStyle: WidgetStatePropertyAll(body),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: popup,
        surfaceTintColor: Colors.transparent,
        barrierColor: Palette.night.withValues(alpha: 0.6),
        iconColor: scheme.secondary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: popupEdge),
        titleTextStyle: head(TextStyle(fontSize: 24, color: scheme.onSurface)),
        contentTextStyle: body,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: body.copyWith(color: scheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      tooltipTheme: TooltipThemeData(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: scheme.inverseSurface, borderRadius: BorderRadius.circular(8)),
        textStyle: body.copyWith(fontSize: 14, color: scheme.onInverseSurface),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: popup,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: Palette.teal,
        headerForegroundColor: Colors.white,
        subHeaderForegroundColor: scheme.onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: popupEdge),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          textStyle: button,
          shape: buttonShape,
        ).copyWith(side: focusRing(null)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          textStyle: button,
          shape: buttonShape,
          foregroundColor: scheme.secondary,
        ).copyWith(
          // The edge of a button needs 3:1 on the page.
          side: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.focused)
                ? BorderSide(color: scheme.onSurface, width: 3)
                : BorderSide(color: s.contains(WidgetState.disabled) ? scheme.outlineVariant : scheme.outline, width: 1.5),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          textStyle: button,
          foregroundColor: scheme.secondary,
          shape: buttonShape,
        ).copyWith(side: focusRing(null)),
      ),
      extensions: [dark ? QueueStatusColors.dark : QueueStatusColors.light],
    );
  }
}

/// One colour per queue step status, used on staff screens, the patient card and the display.
/// Read with: `Theme.of(context).extension<QueueStatusColors>()!`
@immutable
class QueueStatusColors extends ThemeExtension<QueueStatusColors> {
  const QueueStatusColors({
    required this.waiting,
    required this.called,
    required this.inService,
    required this.completed,
    required this.skipped,
    required this.priority,
  });

  final Color waiting;
  final Color called;
  final Color inService;
  final Color completed;
  final Color skipped;
  final Color priority;

  static const light = QueueStatusColors(
    waiting: Color(0xFF41566B),
    called: Color(0xFFB45309),
    inService: Color(0xFF0A7F53),
    completed: Color(0xFF6B7280),
    skipped: Color(0xFFB91C1C),
    priority: Color(0xFF6D28D9),
  );

  static const dark = QueueStatusColors(
    waiting: Color(0xFFA9BCD0),
    called: Color(0xFFFBBF24),
    inService: Color(0xFF4FD39B),
    completed: Color(0xFF9CA3AF),
    skipped: Color(0xFFF87171),
    priority: Color(0xFFC4B5FD),
  );

  /// Colour for a database `step_status` value.
  Color forStatus(String status) => switch (status) {
    'waiting' => waiting,
    'called' => called,
    'in_service' => inService,
    'completed' => completed,
    'skipped' || 'not_served' || 'cancelled' => skipped,
    _ => waiting,
  };

  @override
  QueueStatusColors copyWith({
    Color? waiting,
    Color? called,
    Color? inService,
    Color? completed,
    Color? skipped,
    Color? priority,
  }) => QueueStatusColors(
    waiting: waiting ?? this.waiting,
    called: called ?? this.called,
    inService: inService ?? this.inService,
    completed: completed ?? this.completed,
    skipped: skipped ?? this.skipped,
    priority: priority ?? this.priority,
  );

  @override
  QueueStatusColors lerp(QueueStatusColors? other, double t) {
    if (other == null) return this;
    return QueueStatusColors(
      waiting: Color.lerp(waiting, other.waiting, t)!,
      called: Color.lerp(called, other.called, t)!,
      inService: Color.lerp(inService, other.inService, t)!,
      completed: Color.lerp(completed, other.completed, t)!,
      skipped: Color.lerp(skipped, other.skipped, t)!,
      priority: Color.lerp(priority, other.priority, t)!,
    );
  }
}
