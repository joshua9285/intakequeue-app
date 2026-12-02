import 'package:material_ui/material_ui.dart';

/// IntakeQueue look: Material 3, one health green, clear contrast for older patients and
/// a bright high-contrast style for the waiting-area TV.
class AppTheme {
  const AppTheme._();

  static const seed = Color(0xFF0A7F53);

  static ThemeData get light => _build(ColorScheme.fromSeed(seedColor: seed));

  /// For the public display: dark background, very large numbers, readable from across the room.
  static ThemeData get display {
    final base = _build(ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark));
    return base.copyWith(
      scaffoldBackgroundColor: const Color(0xFF0B1210),
      textTheme: base.textTheme.copyWith(
        displayLarge: base.textTheme.displayLarge?.copyWith(fontSize: 120, fontWeight: FontWeight.w800, height: 1),
        displayMedium: base.textTheme.displayMedium?.copyWith(fontSize: 64, fontWeight: FontWeight.w700),
      ),
    );
  }

  static ThemeData _build(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? null : const Color(0xFFF7F8F7),
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? null : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), filled: false),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 48), textStyle: const TextStyle(fontSize: 16)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), textStyle: const TextStyle(fontSize: 16)),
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
