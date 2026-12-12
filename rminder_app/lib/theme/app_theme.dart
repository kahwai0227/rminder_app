import 'package:flutter/material.dart';

/// Semantic finance colors that adapt cleanly between light and dark modes.
@immutable
class FinanceColors extends ThemeExtension<FinanceColors> {
  final Color positive;
  final Color positiveContainer;
  final Color negative;
  final Color negativeContainer;
  final Color warning;
  final Color warningContainer;
  final Color savings;
  final Color savingsContainer;
  final Color debt;
  final Color debtContainer;
  final Color expense;
  final Color expenseContainer;
  final Color heroStart;
  final Color heroEnd;
  final Color onHero;
  final Color onHeroMuted;

  const FinanceColors({
    required this.positive,
    required this.positiveContainer,
    required this.negative,
    required this.negativeContainer,
    required this.warning,
    required this.warningContainer,
    required this.savings,
    required this.savingsContainer,
    required this.debt,
    required this.debtContainer,
    required this.expense,
    required this.expenseContainer,
    required this.heroStart,
    required this.heroEnd,
    required this.onHero,
    required this.onHeroMuted,
  });

  static const light = FinanceColors(
    positive: Color(0xFF0F8A5F),
    positiveContainer: Color(0xFFE6F6F0),
    negative: Color(0xFFC83532),
    negativeContainer: Color(0xFFFDECEC),
    warning: Color(0xFFB4690E),
    warningContainer: Color(0xFFFFF5E5),
    savings: Color(0xFF0F766E),
    savingsContainer: Color(0xFFE5F4F2),
    debt: Color(0xFF4F46E5),
    debtContainer: Color(0xFFEEF0FF),
    expense: Color(0xFFD97706),
    expenseContainer: Color(0xFFFEF3E2),
    heroStart: Color(0xFF0B5D56),
    heroEnd: Color(0xFF134E4A),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xCCFFFFFF),
  );

  static const dark = FinanceColors(
    positive: Color(0xFF4ADE80),
    positiveContainer: Color(0xFF123226),
    negative: Color(0xFFF87171),
    negativeContainer: Color(0xFF3A1B1C),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF382A11),
    savings: Color(0xFF2DD4BF),
    savingsContainer: Color(0xFF12302E),
    debt: Color(0xFF818CF8),
    debtContainer: Color(0xFF1E2042),
    expense: Color(0xFFFBBF24),
    expenseContainer: Color(0xFF362812),
    heroStart: Color(0xFF0E4B46),
    heroEnd: Color(0xFF0A2E2C),
    onHero: Color(0xFFF8FAFC),
    onHeroMuted: Color(0xB8F8FAFC),
  );

  @override
  FinanceColors copyWith({
    Color? positive,
    Color? positiveContainer,
    Color? negative,
    Color? negativeContainer,
    Color? warning,
    Color? warningContainer,
    Color? savings,
    Color? savingsContainer,
    Color? debt,
    Color? debtContainer,
    Color? expense,
    Color? expenseContainer,
    Color? heroStart,
    Color? heroEnd,
    Color? onHero,
    Color? onHeroMuted,
  }) {
    return FinanceColors(
      positive: positive ?? this.positive,
      positiveContainer: positiveContainer ?? this.positiveContainer,
      negative: negative ?? this.negative,
      negativeContainer: negativeContainer ?? this.negativeContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      savings: savings ?? this.savings,
      savingsContainer: savingsContainer ?? this.savingsContainer,
      debt: debt ?? this.debt,
      debtContainer: debtContainer ?? this.debtContainer,
      expense: expense ?? this.expense,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      heroStart: heroStart ?? this.heroStart,
      heroEnd: heroEnd ?? this.heroEnd,
      onHero: onHero ?? this.onHero,
      onHeroMuted: onHeroMuted ?? this.onHeroMuted,
    );
  }

  @override
  FinanceColors lerp(ThemeExtension<FinanceColors>? other, double t) {
    if (other is! FinanceColors) return this;
    return FinanceColors(
      positive: Color.lerp(positive, other.positive, t)!,
      positiveContainer: Color.lerp(
        positiveContainer,
        other.positiveContainer,
        t,
      )!,
      negative: Color.lerp(negative, other.negative, t)!,
      negativeContainer: Color.lerp(
        negativeContainer,
        other.negativeContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      savings: Color.lerp(savings, other.savings, t)!,
      savingsContainer: Color.lerp(
        savingsContainer,
        other.savingsContainer,
        t,
      )!,
      debt: Color.lerp(debt, other.debt, t)!,
      debtContainer: Color.lerp(debtContainer, other.debtContainer, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      expenseContainer: Color.lerp(
        expenseContainer,
        other.expenseContainer,
        t,
      )!,
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      onHero: Color.lerp(onHero, other.onHero, t)!,
      onHeroMuted: Color.lerp(onHeroMuted, other.onHeroMuted, t)!,
    );
  }
}

extension FinanceColorsContext on BuildContext {
  FinanceColors get financeColors =>
      Theme.of(this).extension<FinanceColors>() ?? FinanceColors.light;
}

/// Curated harmonious chart palette for category visualizations.
const List<Color> kChartPalette = [
  Color(0xFF0F766E), // Deep Teal
  Color(0xFF4F46E5), // Indigo
  Color(0xFFD97706), // Warm Amber
  Color(0xFFE11D48), // Rose
  Color(0xFF0891B2), // Cyan
  Color(0xFF7C3AED), // Violet
  Color(0xFF059669), // Emerald
  Color(0xFFEA580C), // Terracotta Orange
  Color(0xFF2563EB), // Cobalt Blue
  Color(0xFF9333EA), // Orchid
];

/// Formats tabular financial amounts with consistent two-decimal precision.
TextStyle tabularAmountStyle(TextStyle? base) {
  return (base ?? const TextStyle(fontSize: 14)).copyWith(
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

class AppTheme {
  AppTheme._();

  static const Color _seedColor = Color(0xFF0F766E);

  static ThemeData light() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.light,
    );
    final scheme = baseScheme.copyWith(
      primary: const Color(0xFF0F766E),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFCCFBF1),
      onPrimaryContainer: const Color(0xFF042F2E),
      secondary: const Color(0xFF3B5B63),
      tertiary: const Color(0xFF0F8A5F),
      error: const Color(0xFFC83532),
      surface: const Color(0xFFFFFFFF),
      surfaceContainerLowest: const Color(0xFFFFFFFF),
      surfaceContainerLow: const Color(0xFFFFFFFF),
      surfaceContainer: const Color(0xFFF8FAFB),
      surfaceContainerHigh: const Color(0xFFF0F4F6),
      surfaceContainerHighest: const Color(0xFFE5ECEF),
      outlineVariant: const Color(0xFFDCE4E8),
    );

    return _buildTheme(
      scheme: scheme,
      scaffoldBg: const Color(0xFFF2F6F8),
      financeColors: FinanceColors.light,
    );
  }

  static ThemeData dark() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: _seedColor,
      brightness: Brightness.dark,
    );
    final scheme = baseScheme.copyWith(
      primary: const Color(0xFF2DD4BF),
      onPrimary: const Color(0xFF042F2E),
      primaryContainer: const Color(0xFF115E59),
      onPrimaryContainer: const Color(0xFFCCFBF1),
      tertiary: const Color(0xFF4ADE80),
      error: const Color(0xFFF87171),
      surface: const Color(0xFF141B1F),
      surfaceContainerLowest: const Color(0xFF0E1417),
      surfaceContainerLow: const Color(0xFF172024),
      surfaceContainer: const Color(0xFF1B252A),
      surfaceContainerHigh: const Color(0xFF233037),
      surfaceContainerHighest: const Color(0xFF2C3B43),
      outlineVariant: const Color(0xFF2A3840),
    );

    return _buildTheme(
      scheme: scheme,
      scaffoldBg: const Color(0xFF0E1417),
      financeColors: FinanceColors.dark,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color scaffoldBg,
    required FinanceColors financeColors,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      extensions: [financeColors],
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: InkRipple.splashFactory,
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        titleSmall: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(fontSize: 15, height: 1.35),
        bodyMedium: TextStyle(fontSize: 13.5, height: 1.35),
        bodySmall: TextStyle(fontSize: 12, height: 1.3),
        labelLarge: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 56,
        titleSpacing: 16,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 21,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
        ),
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        dense: false,
        visualDensity: VisualDensity.standard,
        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: false,
        filled: true,
        fillColor: isDark ? scheme.surfaceContainer : const Color(0xFFF8FAFB),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(48, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 42),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(40, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(
        thickness: 1,
        color: scheme.outlineVariant.withValues(alpha: 0.65),
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        showCloseIcon: true,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        borderRadius: BorderRadius.circular(999),
        linearTrackColor: scheme.surfaceContainerHighest,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.22 : 0.12),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.primary, size: 22);
          }
          return IconThemeData(color: scheme.onSurfaceVariant, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: scheme.primary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            );
          }
          return TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
      popupMenuTheme: PopupMenuThemeData(
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
