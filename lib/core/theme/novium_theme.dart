import 'package:flutter/services.dart';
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
    id: 'mono',
    name: 'Silver',
    primary: Color(0xFFF4F4F5),
    secondary: Color(0xFFD4D4D8),
    tertiary: Color(0xFF71717A),
  ),
  AccentPalette(
    id: 'steel',
    name: 'Steel',
    primary: Color(0xFF60A5FA),
    secondary: Color(0xFF93C5FD),
    tertiary: Color(0xFF2563EB),
  ),
  AccentPalette(
    id: 'emerald',
    name: 'Emerald',
    primary: Color(0xFF34D399),
    secondary: Color(0xFF6EE7B7),
    tertiary: Color(0xFF059669),
  ),
  AccentPalette(
    id: 'sunset',
    name: 'Amber',
    primary: Color(0xFFF59E0B),
    secondary: Color(0xFFFBBF24),
    tertiary: Color(0xFFD97706),
  ),
  AccentPalette(
    id: 'crimson',
    name: 'Crimson',
    primary: Color(0xFFF87171),
    secondary: Color(0xFFFCA5A5),
    tertiary: Color(0xFFDC2626),
  ),
];

AccentPalette accentPaletteById(String? id) {
  final normalized = id == 'cyan' ? 'steel' : id;
  for (final palette in noviumAccentPalettes) {
    if (palette.id == normalized) return palette;
  }
  return noviumAccentPalettes.first;
}

/// Picks dark or light foreground ink for [color] by maximizing WCAG contrast.
/// The dark ink (#09090B) has luminance ~0.003, so it wins once the
/// background luminance exceeds ~0.186 (covers silver, steel, emerald, amber, crimson).
Color inkOn(Color color) {
  final luminance = color.computeLuminance();
  final contrastWithDark = (luminance + 0.05) / (0.003 + 0.05);
  final contrastWithLight = (1.0 + 0.05) / (luminance + 0.05);
  return contrastWithDark >= contrastWithLight
      ? const Color(0xFF09090B)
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
      bg: oledBlack ? const Color(0xFF000000) : const Color(0xFF09090B),
      bgAccent: oledBlack ? const Color(0xFF060607) : const Color(0xFF0E0E11),
      surface: oledBlack ? const Color(0xFF0B0B0D) : const Color(0xFF131316),
      surfaceHigh: oledBlack
          ? const Color(0xFF141417)
          : const Color(0xFF1C1C20),
      border: Colors.white.withValues(alpha: 0.08),
      borderStrong: Colors.white.withValues(alpha: 0.14),
      textPrimary: const Color(0xFFF4F4F5),
      textSecondary: const Color(0xFFA1A1AA),
      textMuted: const Color(0xFF8E8E98),
      accent: accent.primary,
      accent2: accent.secondary,
      accent3: accent.tertiary,
      success: const Color(0xFF22C55E),
      warning: const Color(0xFFF59E0B),
      danger: const Color(0xFFEF4444),
      isOled: oledBlack,
    );
  }

  LinearGradient get accentGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accent2],
  );

  LinearGradient get cardSheen => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.white.withValues(alpha: 0.03),
      Colors.transparent,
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
  const fontFamily = 'Inter';

  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: palette.bg,
    canvasColor: palette.bg,
    colorScheme: ColorScheme.dark(
      primary: palette.accent,
      onPrimary: inkOn(palette.accent),
      secondary: palette.accent2,
      onSecondary: inkOn(palette.accent2),
      tertiary: palette.accent3,
      onTertiary: inkOn(palette.accent3),
      surface: palette.surface,
      onSurface: palette.textPrimary,
      error: palette.danger,
      onError: Colors.white,
      outline: palette.borderStrong,
      outlineVariant: palette.border,
      surfaceContainerHighest: palette.surfaceHigh,
      surfaceContainerHigh: palette.surfaceHigh,
      surfaceContainer: palette.surface,
      surfaceContainerLow: palette.bgAccent,
      surfaceContainerLowest: palette.bg,
    ),
    splashFactory: InkRipple.splashFactory,
    highlightColor: Colors.white.withValues(alpha: 0.04),
    hoverColor: Colors.white.withValues(alpha: 0.05),
  );

  final textTheme = base.textTheme
      .apply(
        fontFamily: fontFamily,
        bodyColor: palette.textPrimary,
        displayColor: palette.textPrimary,
      )
      .copyWith(
        displayLarge: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 34,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.7,
          height: 1.08,
        ).copyWith(color: palette.textPrimary),
        displayMedium: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 28,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.55,
          height: 1.1,
        ).copyWith(color: palette.textPrimary),
        headlineLarge: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.45,
          height: 1.16,
        ).copyWith(color: palette.textPrimary),
        headlineMedium: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          height: 1.2,
        ).copyWith(color: palette.textPrimary),
        headlineSmall: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ).copyWith(color: palette.textPrimary),
        titleLarge: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ).copyWith(color: palette.textPrimary),
        titleMedium: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ).copyWith(color: palette.textPrimary),
        titleSmall: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ).copyWith(color: palette.textPrimary),
        bodyLarge: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 14.5,
          fontWeight: FontWeight.w400,
          height: 1.45,
        ).copyWith(color: palette.textPrimary),
        bodyMedium: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          height: 1.4,
        ).copyWith(color: palette.textSecondary),
        bodySmall: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w400,
          height: 1.35,
        ).copyWith(color: palette.textMuted),
        labelLarge: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        labelMedium: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
        labelSmall: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      );

  return base.copyWith(
    textTheme: textTheme,
    extensions: [palette],
    appBarTheme: AppBarTheme(
      backgroundColor: palette.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: palette.textPrimary,
      iconTheme: IconThemeData(color: palette.textPrimary),
      titleTextStyle: textTheme.titleLarge,
      systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: palette.bg,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: palette.surfaceHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.borderStrong),
      ),
      textStyle: textTheme.bodySmall?.copyWith(color: palette.textPrimary),
    ),
    focusColor: palette.accent.withValues(alpha: 0.28),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(
          fallbackColor: palette.bg,
        ),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(
          backgroundColor: palette.bg,
        ),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(
          backgroundColor: palette.bg,
        ),
        TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(
          backgroundColor: palette.bg,
        ),
      },
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surface,
      isDense: true,
      hintStyle: TextStyle(
        fontFamily: fontFamily,
        color: palette.textMuted,
        fontWeight: FontWeight.w400,
        fontSize: 13.5,
      ),
      labelStyle: TextStyle(
        fontFamily: fontFamily,
        color: palette.textSecondary,
        fontSize: 13,
      ),
      floatingLabelStyle: TextStyle(
        fontFamily: fontFamily,
        color: palette.accent,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: palette.textMuted,
      suffixIconColor: palette.textMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: palette.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: palette.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: palette.accent, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: palette.danger.withValues(alpha: 0.75)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(color: palette.danger, width: 1.2),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: palette.accent,
      selectionColor: palette.accent.withValues(alpha: 0.3),
      selectionHandleColor: palette.accent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.surfaceHigh,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.borderStrong),
      ),
      contentTextStyle: TextStyle(
        fontFamily: fontFamily,
        color: palette.textPrimary,
        fontWeight: FontWeight.w500,
        fontSize: 13,
      ),
      actionTextColor: palette.accent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.borderStrong),
      ),
      textStyle: textTheme.bodyMedium?.copyWith(color: palette.textPrimary),
    ),
    dividerTheme: DividerThemeData(
      color: palette.border,
      thickness: 1,
      space: 1,
    ),
    iconTheme: IconThemeData(color: palette.textSecondary, size: 20),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      selectedColor: palette.accent.withValues(alpha: 0.16),
      disabledColor: palette.surface.withValues(alpha: 0.4),
      side: BorderSide(color: palette.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      labelStyle: textTheme.labelMedium?.copyWith(color: palette.textSecondary),
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(
        color: palette.textPrimary,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.accent,
        textStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.accent,
        foregroundColor: inkOn(palette.accent),
        textStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.textPrimary,
        side: BorderSide(color: palette.borderStrong),
        textStyle: const TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
          begin: const Offset(0, 0.03),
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
