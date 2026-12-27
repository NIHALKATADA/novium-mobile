import 'package:material_ui/material_ui.dart';

class AccentPalette {
  const AccentPalette({
    required this.id,
    required this.name,
    required this.primary,
    required this.secondary,
    required this.tertiary,
  });

  final String id;
  final String name;
  final Color primary;
  final Color secondary;
  final Color tertiary;

  List<Color> get gradient => [primary, secondary];
}

const List<AccentPalette> noviumAccentPalettes = [
  AccentPalette(
    id: 'violet',
    name: 'Violet',
    primary: Color(0xFFBD93F9),
    secondary: Color(0xFF8BE9FD),
    tertiary: Color(0xFFFF79C6),
  ),
  AccentPalette(
    id: 'cyan',
    name: 'Ocean',
    primary: Color(0xFF67E8F9),
    secondary: Color(0xFF818CF8),
    tertiary: Color(0xFF34D399),
  ),
  AccentPalette(
    id: 'emerald',
    name: 'Emerald',
    primary: Color(0xFF34D399),
    secondary: Color(0xFFA3E635),
    tertiary: Color(0xFF22D3EE),
  ),
  AccentPalette(
    id: 'sunset',
    name: 'Sunset',
    primary: Color(0xFFFB923C),
    secondary: Color(0xFFF472B6),
    tertiary: Color(0xFFFBBF24),
  ),
  AccentPalette(
    id: 'mono',
    name: 'Mono',
    primary: Color(0xFFE4E4E7),
    secondary: Color(0xFFA1A1AA),
    tertiary: Color(0xFF71717A),
  ),
];

AccentPalette accentPaletteById(String? id) {
  for (final palette in noviumAccentPalettes) {
    if (palette.id == id) return palette;
  }
  return noviumAccentPalettes.first;
}

Color inkOn(Color color) {
  return color.computeLuminance() > 0.52
      ? const Color(0xFF090B12)
      : Colors.white;
}

class NoviumPalette extends ThemeExtension<NoviumPalette> {
  const NoviumPalette({
    required this.bg,
    required this.bgAccent,
    required this.surface,
    required this.surfaceHigh,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accent2,
    required this.accent3,
    required this.success,
    required this.warning,
    required this.danger,
    required this.isOled,
  });

  final Color bg;
  final Color bgAccent;
  final Color surface;
  final Color surfaceHigh;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accent2;
  final Color accent3;
  final Color success;
  final Color warning;
  final Color danger;
  final bool isOled;

  factory NoviumPalette.forTheme({
    required AccentPalette accent,
    required bool oledBlack,
  }) {
    return NoviumPalette(
      bg: oledBlack ? const Color(0xFF03050A) : const Color(0xFF0A0D16),
      bgAccent: oledBlack ? const Color(0xFF070B14) : const Color(0xFF0F1320),
      surface: oledBlack ? const Color(0xFF0B0F19) : const Color(0xFF141927),
      surfaceHigh: oledBlack
          ? const Color(0xFF141A27)
          : const Color(0xFF1C2234),
      border: Colors.white.withValues(alpha: 0.075),
      borderStrong: Colors.white.withValues(alpha: 0.14),
      textPrimary: const Color(0xFFF4F7FB),
      textSecondary: const Color(0xFFB7C0D4),
      textMuted: const Color(0xFF7D889F),
      accent: accent.primary,
      accent2: accent.secondary,
      accent3: accent.tertiary,
      success: const Color(0xFF4ADE80),
      warning: const Color(0xFFFBBF24),
      danger: const Color(0xFFFB7185),
      isOled: oledBlack,
    );
  }

  LinearGradient get accentGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accent2],
  );

  LinearGradient get cardSheen => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Colors.white.withValues(alpha: 0.055),
      Colors.white.withValues(alpha: 0.015),
    ],
  );

  @override
  NoviumPalette copyWith({
    Color? bg,
    Color? bgAccent,
    Color? surface,
    Color? surfaceHigh,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accent2,
    Color? accent3,
    Color? success,
    Color? warning,
    Color? danger,
    bool? isOled,
  }) {
    return NoviumPalette(
      bg: bg ?? this.bg,
      bgAccent: bgAccent ?? this.bgAccent,
      surface: surface ?? this.surface,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accent2: accent2 ?? this.accent2,
      accent3: accent3 ?? this.accent3,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      isOled: isOled ?? this.isOled,
    );
  }

  @override
  NoviumPalette lerp(ThemeExtension<NoviumPalette>? other, double t) {
    if (other is! NoviumPalette) return this;
    return NoviumPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      bgAccent: Color.lerp(bgAccent, other.bgAccent, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceHigh: Color.lerp(surfaceHigh, other.surfaceHigh, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accent2: Color.lerp(accent2, other.accent2, t)!,
      accent3: Color.lerp(accent3, other.accent3, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      isOled: t < 0.5 ? isOled : other.isOled,
    );
  }
}

ThemeData buildNoviumTheme({
  required String accentId,
  required bool oledBlack,
}) {
  final accent = accentPaletteById(accentId);
  final palette = NoviumPalette.forTheme(accent: accent, oledBlack: oledBlack);
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: palette.bg,
    canvasColor: palette.bg,
    colorScheme: ColorScheme.dark(
      primary: palette.accent,
      onPrimary: inkOn(palette.accent),
      secondary: palette.accent2,
      onSecondary: const Color(0xFF041016),
      tertiary: palette.accent3,
      onTertiary: const Color(0xFF190814),
      surface: palette.surface,
      onSurface: palette.textPrimary,
      error: palette.danger,
      onError: const Color(0xFF22060B),
      outline: palette.borderStrong,
      outlineVariant: palette.border,
      surfaceContainerHighest: palette.surfaceHigh,
      surfaceContainerHigh: palette.surfaceHigh,
      surfaceContainer: palette.surface,
      surfaceContainerLow: palette.bgAccent,
      surfaceContainerLowest: palette.bg,
    ),
    splashFactory: InkSparkle.splashFactory,
    highlightColor: Colors.white.withValues(alpha: 0.04),
    hoverColor: Colors.white.withValues(alpha: 0.05),
    fontFamily: null,
  );

  final textTheme = base.textTheme.copyWith(
    displayLarge: base.textTheme.displayLarge?.copyWith(
      fontSize: 38,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.4,
      height: 1.05,
      color: palette.textPrimary,
    ),
    displayMedium: base.textTheme.displayMedium?.copyWith(
      fontSize: 32,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.1,
      height: 1.08,
      color: palette.textPrimary,
    ),
    headlineLarge: base.textTheme.headlineLarge?.copyWith(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.9,
      height: 1.12,
      color: palette.textPrimary,
    ),
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontSize: 23,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
      height: 1.15,
      color: palette.textPrimary,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      color: palette.textPrimary,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.25,
      color: palette.textPrimary,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontSize: 15.5,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.1,
      color: palette.textPrimary,
    ),
    titleSmall: base.textTheme.titleSmall?.copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: palette.textPrimary,
    ),
    bodyLarge: base.textTheme.bodyLarge?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      height: 1.45,
      color: palette.textPrimary,
    ),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.4,
      color: palette.textSecondary,
    ),
    bodySmall: base.textTheme.bodySmall?.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.35,
      color: palette.textMuted,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.1,
    ),
    labelMedium: base.textTheme.labelMedium?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    labelSmall: base.textTheme.labelSmall?.copyWith(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.15,
    ),
  );

  return base.copyWith(
    textTheme: textTheme,
    extensions: [palette],
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: NoviumPageTransitionsBuilder(),
        TargetPlatform.iOS: NoviumPageTransitionsBuilder(),
        TargetPlatform.macOS: NoviumPageTransitionsBuilder(),
        TargetPlatform.windows: NoviumPageTransitionsBuilder(),
        TargetPlatform.linux: NoviumPageTransitionsBuilder(),
        TargetPlatform.fuchsia: NoviumPageTransitionsBuilder(),
      },
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceHigh.withValues(alpha: 0.72),
      hintStyle: TextStyle(
        color: palette.textMuted,
        fontWeight: FontWeight.w500,
      ),
      labelStyle: TextStyle(color: palette.textSecondary),
      floatingLabelStyle: TextStyle(
        color: palette.accent,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: palette.textMuted,
      suffixIconColor: palette.textMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: palette.accent.withValues(alpha: 0.85),
          width: 1.4,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.danger.withValues(alpha: 0.75)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: palette.danger, width: 1.4),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: palette.accent,
      selectionColor: palette.accent.withValues(alpha: 0.35),
      selectionHandleColor: palette.accent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.surfaceHigh,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.borderStrong),
      ),
      contentTextStyle: TextStyle(
        color: palette.textPrimary,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
      actionTextColor: palette.accent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: palette.borderStrong),
      ),
      titleTextStyle: textTheme.headlineSmall,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      modalBackgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderStrong),
      ),
      textStyle: textTheme.bodyMedium?.copyWith(color: palette.textPrimary),
    ),
    dividerTheme: DividerThemeData(
      color: palette.border,
      thickness: 1,
      space: 1,
    ),
    iconTheme: IconThemeData(color: palette.textSecondary, size: 22),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surfaceHigh.withValues(alpha: 0.7),
      selectedColor: palette.accent.withValues(alpha: 0.2),
      disabledColor: palette.surfaceHigh.withValues(alpha: 0.35),
      side: BorderSide(color: palette.border),
      shape: const StadiumBorder(),
      labelStyle: textTheme.labelMedium?.copyWith(color: palette.textSecondary),
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(
        color: palette.textPrimary,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.accent,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: inkOn(palette.accent),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.textPrimary,
        side: BorderSide(color: palette.borderStrong),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return inkOn(palette.accent);
        return palette.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return palette.accent;
        return palette.surfaceHigh;
      }),
      trackOutlineColor: WidgetStateProperty.all(palette.border),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: palette.accent,
      linearTrackColor: Colors.white.withValues(alpha: 0.08),
    ),
  );
}

class NoviumPageTransitionsBuilder extends PageTransitionsBuilder {
  const NoviumPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.045),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

extension NoviumThemeContext on BuildContext {
  NoviumPalette get palette =>
      Theme.of(this).extension<NoviumPalette>() ??
      NoviumPalette.forTheme(
        accent: noviumAccentPalettes.first,
        oledBlack: true,
      );
  TextTheme get texts => Theme.of(this).textTheme;
}
