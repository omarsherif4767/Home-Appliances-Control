import 'package:material_ui/material_ui.dart';

/// The app's colours: soft lavender background, white cards, and bright
/// gradients (purple, teal, warm yellow, red) for things that are on.
class Palette {
  const Palette._({
    required this.background,
    required this.card,
    required this.ink,
    required this.muted,
    required this.shadow,
    required this.good,
    required this.careful,
  });

  /// Screen background.
  final Color background;

  /// White cards (dark violet in dark mode).
  final Color card;

  /// Main text.
  final Color ink;

  /// Secondary text.
  final Color muted;

  /// Soft shadow under the cards.
  final Color shadow;

  /// Door closed, board connected.
  final Color good;

  /// Door open, no data from the board.
  final Color careful;

  // Gradients, light colour first. White text is used on the darker end.
  static const purple = [Color(0xFFA58BFF), Color(0xFF6A48F0)];
  static const teal = [Color(0xFF3DDBC6), Color(0xFF0E9C90)];
  static const warm = [Color(0xFFFFE07A), Color(0xFFFFA53D)];
  static const hot = [Color(0xFFFF8A80), Color(0xFFE0304E)];
  static const pink = [Color(0xFFF7A6F2), Color(0xFFC85BE0)];
  static const orange = [Color(0xFFFFC56B), Color(0xFFF2852E)];

  /// Dark brown text on the warm (lamp on) gradient.
  static const onWarm = Color(0xFF3B2300);

  static const light = Palette._(
    background: Color(0xFFE9EBFD),
    card: Colors.white,
    ink: Color(0xFF1F1A3D),
    muted: Color(0xFF5E5982),
    shadow: Color(0x297B61FF),
    good: Color(0xFF17663A),
    careful: Color(0xFF9A4A00),
  );

  static const dark = Palette._(
    background: Color(0xFF15122C),
    card: Color(0xFF241F47),
    ink: Color(0xFFF1EEFF),
    muted: Color(0xFFB3ADD9),
    shadow: Color(0x66000000),
    good: Color(0xFF86DDA2),
    careful: Color(0xFFFFB77C),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light ? light : dark;
}

/// A gradient from the top-left corner to the bottom-right corner.
LinearGradient diagonal(List<Color> colors) => LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    );

/// The soft shadow that makes white cards float above the background.
List<BoxShadow> softShadow(Palette p) => [
      BoxShadow(color: p.shadow, blurRadius: 30, offset: const Offset(0, 12)),
    ];

/// A coloured shadow under a gradient card, in the gradient's dark colour.
List<BoxShadow> glowShadow(List<Color> gradient) => [
      BoxShadow(
        color: gradient.last.withValues(alpha: 0.38),
        blurRadius: 26,
        offset: const Offset(0, 14),
      ),
    ];

ThemeData appTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final p = light ? Palette.light : Palette.dark;
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xFF7C5CFA),
    brightness: brightness,
  ).copyWith(
    primary: light ? const Color(0xFF6A48F0) : const Color(0xFFB9A6FF),
    surface: p.background,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
  );
  final base = ThemeData(colorScheme: colors, useMaterial3: true);
  final text = base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink);
  return base.copyWith(
    scaffoldBackgroundColor: p.background,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      foregroundColor: p.ink,
      titleTextStyle: text.headlineSmall?.copyWith(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: p.ink,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: p.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide.none,
      backgroundColor: p.card,
      selectedColor: colors.primaryContainer,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        textStyle: text.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    // A floating message does not cover the whole bottom of the screen.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: text.bodyMedium?.copyWith(
        color: p.background,
        fontSize: 15,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
}
