import 'package:material_ui/material_ui.dart';

/// 8px Material UI spacing grid (`AppSpacing.of(2) == 16.0`).
class AppSpacing {
  AppSpacing._();

  static const double unit = 8.0;

  static double of(double multiplier) => multiplier * unit;

  static const double xs = 4.0; // 0.5x
  static const double sm = 8.0; // 1x
  static const double md = 12.0; // 1.5x
  static const double lg = 16.0; // 2x
  static const double xl = 24.0; // 3x
  static const double xxl = 32.0; // 4x
  static const double xxxl = 40.0; // 5x
}

/// Standard responsive breakpoints aligned with Material UI & Material 3.
class AppBreakpoints {
  AppBreakpoints._();

  static const double sm = 600.0;
  static const double md = 840.0; // Desktop workspace threshold
  static const double lg = 1180.0; // Multi-column expanded desktop
  static const double xl = 1480.0;
}

/// Custom semantic palette tokens attached to [ThemeData.extensions].
@immutable
class FocusMemePalette extends ThemeExtension<FocusMemePalette> {
  const FocusMemePalette({
    required this.focusAccent,
    required this.focusContainer,
    required this.breakAccent,
    required this.breakContainer,
    required this.streakAccent,
    required this.streakContainer,
    required this.storageAccent,
    required this.storageContainer,
    required this.panelBorder,
    required this.desktopCanvas,
    required this.desktopSidebar,
    required this.desktopPanel,
    required this.mobileCard,
  });

  final Color focusAccent;
  final Color focusContainer;
  final Color breakAccent;
  final Color breakContainer;
  final Color streakAccent;
  final Color streakContainer;
  final Color storageAccent;
  final Color storageContainer;
  final Color panelBorder;
  final Color desktopCanvas;
  final Color desktopSidebar;
  final Color desktopPanel;
  final Color mobileCard;

  static const FocusMemePalette light = FocusMemePalette(
    focusAccent: Color(0xFF4F46E5),
    focusContainer: Color(0xFFEEF2FF),
    breakAccent: Color(0xFF0D9488),
    breakContainer: Color(0xFFCCFBF1),
    streakAccent: Color(0xFFD97706),
    streakContainer: Color(0xFFFEF3C7),
    storageAccent: Color(0xFF059669),
    storageContainer: Color(0xFFD1FAE5),
    panelBorder: Color(0xFFE2E8F0),
    desktopCanvas: Color(0xFFF4F6FB),
    desktopSidebar: Color(0xFFFFFFFF),
    desktopPanel: Color(0xFFFFFFFF),
    mobileCard: Color(0xFFFFFFFF),
  );

  static const FocusMemePalette dark = FocusMemePalette(
    focusAccent: Color(0xFF818CF8),
    focusContainer: Color(0xFF1E1B4B),
    breakAccent: Color(0xFF2DD4BF),
    breakContainer: Color(0xFF113532),
    streakAccent: Color(0xFFFBBF24),
    streakContainer: Color(0xFF3B280B),
    storageAccent: Color(0xFF34D399),
    storageContainer: Color(0xFF0B3527),
    panelBorder: Color(0xFF262B38),
    desktopCanvas: Color(0xFF0E1117),
    desktopSidebar: Color(0xFF131720),
    desktopPanel: Color(0xFF161B26),
    mobileCard: Color(0xFF181D28),
  );

  static const FocusMemePalette amoled = FocusMemePalette(
    focusAccent: Color(0xFF818CF8),
    focusContainer: Color(0xFF151336),
    breakAccent: Color(0xFF2DD4BF),
    breakContainer: Color(0xFF0B2725),
    streakAccent: Color(0xFFFBBF24),
    streakContainer: Color(0xFF2B1D07),
    storageAccent: Color(0xFF34D399),
    storageContainer: Color(0xFF07281D),
    panelBorder: Color(0xFF1E222B),
    desktopCanvas: Color(0xFF000000),
    desktopSidebar: Color(0xFF07090D),
    desktopPanel: Color(0xFF0B0E14),
    mobileCard: Color(0xFF0C0F15),
  );

  static FocusMemePalette of(BuildContext context) {
    return Theme.of(context).extension<FocusMemePalette>() ??
        (Theme.of(context).brightness == Brightness.dark ? dark : light);
  }

  @override
  FocusMemePalette copyWith({
    Color? focusAccent,
    Color? focusContainer,
    Color? breakAccent,
    Color? breakContainer,
    Color? streakAccent,
    Color? streakContainer,
    Color? storageAccent,
    Color? storageContainer,
    Color? panelBorder,
    Color? desktopCanvas,
    Color? desktopSidebar,
    Color? desktopPanel,
    Color? mobileCard,
  }) {
    return FocusMemePalette(
      focusAccent: focusAccent ?? this.focusAccent,
      focusContainer: focusContainer ?? this.focusContainer,
      breakAccent: breakAccent ?? this.breakAccent,
      breakContainer: breakContainer ?? this.breakContainer,
      streakAccent: streakAccent ?? this.streakAccent,
      streakContainer: streakContainer ?? this.streakContainer,
      storageAccent: storageAccent ?? this.storageAccent,
      storageContainer: storageContainer ?? this.storageContainer,
      panelBorder: panelBorder ?? this.panelBorder,
      desktopCanvas: desktopCanvas ?? this.desktopCanvas,
      desktopSidebar: desktopSidebar ?? this.desktopSidebar,
      desktopPanel: desktopPanel ?? this.desktopPanel,
      mobileCard: mobileCard ?? this.mobileCard,
    );
  }

  @override
  FocusMemePalette lerp(ThemeExtension<FocusMemePalette>? other, double t) {
    if (other is! FocusMemePalette) return this;
    return FocusMemePalette(
      focusAccent: Color.lerp(focusAccent, other.focusAccent, t)!,
      focusContainer: Color.lerp(focusContainer, other.focusContainer, t)!,
      breakAccent: Color.lerp(breakAccent, other.breakAccent, t)!,
      breakContainer: Color.lerp(breakContainer, other.breakContainer, t)!,
      streakAccent: Color.lerp(streakAccent, other.streakAccent, t)!,
      streakContainer: Color.lerp(streakContainer, other.streakContainer, t)!,
      storageAccent: Color.lerp(storageAccent, other.storageAccent, t)!,
      storageContainer: Color.lerp(
        storageContainer,
        other.storageContainer,
        t,
      )!,
      panelBorder: Color.lerp(panelBorder, other.panelBorder, t)!,
      desktopCanvas: Color.lerp(desktopCanvas, other.desktopCanvas, t)!,
      desktopSidebar: Color.lerp(desktopSidebar, other.desktopSidebar, t)!,
      desktopPanel: Color.lerp(desktopPanel, other.desktopPanel, t)!,
      mobileCard: Color.lerp(mobileCard, other.mobileCard, t)!,
    );
  }
}

/// Centralized Material UI theme factory with global component overrides.
class AppTheme {
  AppTheme._();

  static const Color _seed = Color(0xFF4F46E5);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.light,
      primary: const Color(0xFF4F46E5),
      secondary: const Color(0xFF0D9488),
      tertiary: const Color(0xFFD97706),
      surface: const Color(0xFFF8FAFC),
    );
    return _buildTheme(
      scheme: scheme,
      palette: FocusMemePalette.light,
      scaffoldBackground: const Color(0xFFF5F7FB),
    );
  }

  static ThemeData dark({bool amoled = false}) {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
      primary: const Color(0xFF818CF8),
      secondary: const Color(0xFF2DD4BF),
      tertiary: const Color(0xFFFBBF24),
      surface: amoled ? const Color(0xFF000000) : const Color(0xFF0F131C),
    );
    final palette = amoled ? FocusMemePalette.amoled : FocusMemePalette.dark;
    return _buildTheme(
      scheme: baseScheme,
      palette: palette,
      scaffoldBackground: amoled
          ? const Color(0xFF000000)
          : const Color(0xFF0D1017),
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required FocusMemePalette palette,
    required Color scaffoldBackground,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    final baseText = Typography.material2021().black.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBackground,
      extensions: <ThemeExtension<dynamic>>[palette],
      textTheme: baseText.copyWith(
        displayMedium: baseText.displayMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -1.0,
        ),
        headlineMedium: baseText.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.15,
        ),
        titleSmall: baseText.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        labelLarge: baseText.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: scaffoldBackground,
        foregroundColor: scheme.onSurface,
        titleTextStyle: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: palette.mobileCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.panelBorder, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: palette.panelBorder, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.025),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: palette.panelBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        side: BorderSide(color: palette.panelBorder),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        height: 68,
        backgroundColor: palette.mobileCard,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.22 : 0.14),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.primary, size: 24);
          }
          return IconThemeData(color: scheme.onSurfaceVariant, size: 23);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            );
          }
          return TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          );
        }),
      ),
      dialogTheme: DialogThemeData(
        elevation: 4,
        backgroundColor: palette.desktopPanel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.panelBorder),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.panelBorder,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        borderRadius: BorderRadius.circular(999),
        linearMinHeight: 8,
        linearTrackColor: scheme.primary.withValues(alpha: 0.14),
      ),
    );
  }
}
