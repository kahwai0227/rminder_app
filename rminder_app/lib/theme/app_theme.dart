import 'package:flutter/material.dart';

/// Supported visual design presets for RMinder.
enum AppThemePreset {
  /// Calm Slate & Mint (default — Copilot/Monarch inspired).
  calmSlateMint,

  /// Daylight Fintech (Wise/Revolut inspired crisp high-contrast).
  daylightFintech,

  /// Warm Envelope (YNAB/Monzo inspired warm paper & coral/teal accents).
  tactileEnvelope,
}

/// Semantic finance colors that adapt cleanly across presets and light/dark modes.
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

  /// Default light palette (`calmSlateMint`).
  static const light = FinanceColors(
    positive: Color(0xFF0A6E4B),
    positiveContainer: Color(0xFFE6F6EF),
    negative: Color(0xFFC83532),
    negativeContainer: Color(0xFFFDECEC),
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFEF3C7),
    savings: Color(0xFF0D7A6F),
    savingsContainer: Color(0xFFE0F5F2),
    debt: Color(0xFF4F46E5),
    debtContainer: Color(0xFFEEF2FF),
    expense: Color(0xFF475569),
    expenseContainer: Color(0xFFF1F5F9),
    heroStart: Color(0xFF0F2933),
    heroEnd: Color(0xFF163C47),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xCCFFFFFF),
  );

  /// Default dark palette (`calmSlateMint`).
  static const dark = FinanceColors(
    positive: Color(0xFF34D399),
    positiveContainer: Color(0xFF102E24),
    negative: Color(0xFFF87171),
    negativeContainer: Color(0xFF381B1D),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF332510),
    savings: Color(0xFF2DD4BF),
    savingsContainer: Color(0xFF123532),
    debt: Color(0xFF818CF8),
    debtContainer: Color(0xFF1E2144),
    expense: Color(0xFFCBD5E1),
    expenseContainer: Color(0xFF1E293B),
    heroStart: Color(0xFF132B34),
    heroEnd: Color(0xFF0D1E26),
    onHero: Color(0xFFF8FAFC),
    onHeroMuted: Color(0xB8F8FAFC),
  );

  static const daylightLight = FinanceColors(
    positive: Color(0xFF15803D),
    positiveContainer: Color(0xFFDCFCE7),
    negative: Color(0xFFDC2626),
    negativeContainer: Color(0xFFFEE2E2),
    warning: Color(0xFFC2410C),
    warningContainer: Color(0xFFFFEDD5),
    savings: Color(0xFF0E7490),
    savingsContainer: Color(0xFFCFFAFE),
    debt: Color(0xFF4338CA),
    debtContainer: Color(0xFFE0E7FF),
    expense: Color(0xFF4B5563),
    expenseContainer: Color(0xFFF3F4F6),
    heroStart: Color(0xFF162447),
    heroEnd: Color(0xFF1F3A6E),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xCCFFFFFF),
  );

  static const daylightDark = FinanceColors(
    positive: Color(0xFF4ADE80),
    positiveContainer: Color(0xFF102B1C),
    negative: Color(0xFFF87171),
    negativeContainer: Color(0xFF3B1618),
    warning: Color(0xFFFB923C),
    warningContainer: Color(0xFF331D10),
    savings: Color(0xFF22D3EE),
    savingsContainer: Color(0xFF0F2C33),
    debt: Color(0xFF818CF8),
    debtContainer: Color(0xFF1D2047),
    expense: Color(0xFFCBD5E1),
    expenseContainer: Color(0xFF1F242E),
    heroStart: Color(0xFF17223B),
    heroEnd: Color(0xFF0F172A),
    onHero: Color(0xFFF8FAFC),
    onHeroMuted: Color(0xB8F8FAFC),
  );

  static const envelopeLight = FinanceColors(
    positive: Color(0xFF15803D),
    positiveContainer: Color(0xFFE4F6EA),
    negative: Color(0xFFBE123C),
    negativeContainer: Color(0xFFFFE4E6),
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFEF3C7),
    savings: Color(0xFF0F766E),
    savingsContainer: Color(0xFFE0F4F1),
    debt: Color(0xFF6D28D9),
    debtContainer: Color(0xFFEDE9FE),
    expense: Color(0xFF57534E),
    expenseContainer: Color(0xFFF5F3F0),
    heroStart: Color(0xFF2E2522),
    heroEnd: Color(0xFF44322C),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xCCFFFFFF),
  );

  static const envelopeDark = FinanceColors(
    positive: Color(0xFF4ADE80),
    positiveContainer: Color(0xFF132D1D),
    negative: Color(0xFFFB7185),
    negativeContainer: Color(0xFF3B1520),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF332510),
    savings: Color(0xFF2DD4BF),
    savingsContainer: Color(0xFF123330),
    debt: Color(0xFFA78BFA),
    debtContainer: Color(0xFF271C42),
    expense: Color(0xFFD6D3D1),
    expenseContainer: Color(0xFF262320),
    heroStart: Color(0xFF2C211E),
    heroEnd: Color(0xFF1E1715),
    onHero: Color(0xFFF5F3EF),
    onHeroMuted: Color(0xB8F5F3EF),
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
  Color(0xFF0D7A6F), // Mint Teal
  Color(0xFF4F46E5), // Indigo
  Color(0xFFD97706), // Warm Amber
  Color(0xFFE11D48), // Rose
  Color(0xFF0891B2), // Cyan
  Color(0xFF7C3AED), // Violet
  Color(0xFF059669), // Emerald
  Color(0xFFEA580C), // Terracotta
  Color(0xFF2563EB), // Cobalt
  Color(0xFF9333EA), // Orchid
];

/// Applies tabular figure alignment so financial columns lock vertically with zero jitter.
TextStyle tabularAmountStyle(TextStyle? base) {
  return (base ?? const TextStyle(fontSize: 14)).copyWith(
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

class _PresetPalette {
  final Color scaffoldBg;
  final ColorScheme scheme;
  final FinanceColors financeColors;

  const _PresetPalette({
    required this.scaffoldBg,
    required this.scheme,
    required this.financeColors,
  });
}

class AppTheme {
  AppTheme._();

  static AppThemePreset presetFromStorage(String? value) {
    switch (value) {
      case 'daylight_fintech':
      case 'daylightFintech':
        return AppThemePreset.daylightFintech;
      case 'tactile_envelope':
      case 'tactileEnvelope':
        return AppThemePreset.tactileEnvelope;
      case 'calm_slate_mint':
      case 'calmSlateMint':
      default:
        return AppThemePreset.calmSlateMint;
    }
  }

  static String presetToStorage(AppThemePreset preset) {
    switch (preset) {
      case AppThemePreset.calmSlateMint:
        return 'calm_slate_mint';
      case AppThemePreset.daylightFintech:
        return 'daylight_fintech';
      case AppThemePreset.tactileEnvelope:
        return 'tactile_envelope';
    }
  }

  static String presetLabel(AppThemePreset preset) {
    switch (preset) {
      case AppThemePreset.calmSlateMint:
        return 'Calm Mint';
      case AppThemePreset.daylightFintech:
        return 'Daylight';
      case AppThemePreset.tactileEnvelope:
        return 'Warm Envelope';
    }
  }

  /// Primary accent swatch color for Settings preset selector chips.
  static Color presetAccentPreview(
    AppThemePreset preset,
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;
    switch (preset) {
      case AppThemePreset.calmSlateMint:
        return isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D7A6F);
      case AppThemePreset.daylightFintech:
        return isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
      case AppThemePreset.tactileEnvelope:
        return isDark ? const Color(0xFFFB7160) : const Color(0xFFC63F2D);
    }
  }

  /// Canvas swatch color for Settings preset selector chips.
  static Color presetCanvasPreview(
    AppThemePreset preset,
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;
    switch (preset) {
      case AppThemePreset.calmSlateMint:
        return isDark ? const Color(0xFF0B1117) : const Color(0xFFF3F5F8);
      case AppThemePreset.daylightFintech:
        return isDark ? const Color(0xFF0D0F12) : const Color(0xFFF5F6F8);
      case AppThemePreset.tactileEnvelope:
        return isDark ? const Color(0xFF121110) : const Color(0xFFF7F5F2);
    }
  }

  static ThemeData light({
    AppThemePreset preset = AppThemePreset.calmSlateMint,
  }) {
    final palette = _lightPalette(preset);
    return _buildTheme(palette);
  }

  static ThemeData dark({
    AppThemePreset preset = AppThemePreset.calmSlateMint,
  }) {
    final palette = _darkPalette(preset);
    return _buildTheme(palette);
  }

  static _PresetPalette _lightPalette(AppThemePreset preset) {
    switch (preset) {
      case AppThemePreset.daylightFintech:
        final base = ColorScheme.fromSeed(
          seedColor: const Color(0xFF1D4ED8),
          brightness: Brightness.light,
        );
        return _PresetPalette(
          scaffoldBg: const Color(0xFFF5F6F8),
          financeColors: FinanceColors.daylightLight,
          scheme: base.copyWith(
            primary: const Color(0xFF1D4ED8),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFDBEAFE),
            onPrimaryContainer: const Color(0xFF1E3A8A),
            secondary: const Color(0xFF334155),
            tertiary: const Color(0xFF15803D),
            error: const Color(0xFFDC2626),
            onSurface: const Color(0xFF0E1116),
            onSurfaceVariant: const Color(0xFF5F6875),
            surface: const Color(0xFFFFFFFF),
            surfaceContainerLowest: const Color(0xFFFFFFFF),
            surfaceContainerLow: const Color(0xFFFFFFFF),
            surfaceContainer: const Color(0xFFF0F2F5),
            surfaceContainerHigh: const Color(0xFFE8EBF0),
            surfaceContainerHighest: const Color(0xFFDFE4EC),
            outlineVariant: const Color(0xFFE3E6EC),
          ),
        );

      case AppThemePreset.tactileEnvelope:
        final base = ColorScheme.fromSeed(
          seedColor: const Color(0xFFC63F2D),
          brightness: Brightness.light,
        );
        return _PresetPalette(
          scaffoldBg: const Color(0xFFF7F5F2),
          financeColors: FinanceColors.envelopeLight,
          scheme: base.copyWith(
            primary: const Color(0xFFC63F2D),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFFDEAE7),
            onPrimaryContainer: const Color(0xFF7F1D1D),
            secondary: const Color(0xFF0F766E),
            tertiary: const Color(0xFF15803D),
            error: const Color(0xFFBE123C),
            onSurface: const Color(0xFF1C1917),
            onSurfaceVariant: const Color(0xFF6B655E),
            surface: const Color(0xFFFFFFFF),
            surfaceContainerLowest: const Color(0xFFFFFFFF),
            surfaceContainerLow: const Color(0xFFFFFFFF),
            surfaceContainer: const Color(0xFFF2EFEA),
            surfaceContainerHigh: const Color(0xFFEBE6DF),
            surfaceContainerHighest: const Color(0xFFE3DDD4),
            outlineVariant: const Color(0xFFE6E0D8),
          ),
        );

      case AppThemePreset.calmSlateMint:
        final base = ColorScheme.fromSeed(
          seedColor: const Color(0xFF0D7A6F),
          brightness: Brightness.light,
        );
        return _PresetPalette(
          scaffoldBg: const Color(0xFFF3F5F8),
          financeColors: FinanceColors.light,
          scheme: base.copyWith(
            primary: const Color(0xFF0D7A6F),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFE0F5F2),
            onPrimaryContainer: const Color(0xFF064E46),
            secondary: const Color(0xFF334155),
            tertiary: const Color(0xFF0F8A5F),
            error: const Color(0xFFC83532),
            onSurface: const Color(0xFF0F172A),
            onSurfaceVariant: const Color(0xFF64748B),
            surface: const Color(0xFFFFFFFF),
            surfaceContainerLowest: const Color(0xFFFFFFFF),
            surfaceContainerLow: const Color(0xFFFFFFFF),
            surfaceContainer: const Color(0xFFF8FAFC),
            surfaceContainerHigh: const Color(0xFFEFF3F7),
            surfaceContainerHighest: const Color(0xFFE8EEF3),
            outlineVariant: const Color(0xFFE2E8F0),
          ),
        );
    }
  }

  static _PresetPalette _darkPalette(AppThemePreset preset) {
    switch (preset) {
      case AppThemePreset.daylightFintech:
        final base = ColorScheme.fromSeed(
          seedColor: const Color(0xFF60A5FA),
          brightness: Brightness.dark,
        );
        return _PresetPalette(
          scaffoldBg: const Color(0xFF0D0F12),
          financeColors: FinanceColors.daylightDark,
          scheme: base.copyWith(
            primary: const Color(0xFF60A5FA),
            onPrimary: const Color(0xFF0B1A33),
            primaryContainer: const Color(0xFF172554),
            onPrimaryContainer: const Color(0xFFBFDBFE),
            tertiary: const Color(0xFF4ADE80),
            error: const Color(0xFFF87171),
            onSurface: const Color(0xFFF5F7FA),
            onSurfaceVariant: const Color(0xFF95A0B0),
            surface: const Color(0xFF16191E),
            surfaceContainerLowest: const Color(0xFF0D0F12),
            surfaceContainerLow: const Color(0xFF16191E),
            surfaceContainer: const Color(0xFF1E2229),
            surfaceContainerHigh: const Color(0xFF242933),
            surfaceContainerHighest: const Color(0xFF2C323E),
            outlineVariant: const Color(0xFF282D36),
          ),
        );

      case AppThemePreset.tactileEnvelope:
        final base = ColorScheme.fromSeed(
          seedColor: const Color(0xFFFB7160),
          brightness: Brightness.dark,
        );
        return _PresetPalette(
          scaffoldBg: const Color(0xFF121110),
          financeColors: FinanceColors.envelopeDark,
          scheme: base.copyWith(
            primary: const Color(0xFFFB7160),
            onPrimary: const Color(0xFF2A0D0A),
            primaryContainer: const Color(0xFF3A1C18),
            onPrimaryContainer: const Color(0xFFFECACA),
            secondary: const Color(0xFF2DD4BF),
            tertiary: const Color(0xFF4ADE80),
            error: const Color(0xFFFB7185),
            onSurface: const Color(0xFFF5F3EF),
            onSurfaceVariant: const Color(0xFFA8A095),
            surface: const Color(0xFF1C1A18),
            surfaceContainerLowest: const Color(0xFF121110),
            surfaceContainerLow: const Color(0xFF1C1A18),
            surfaceContainer: const Color(0xFF24211E),
            surfaceContainerHigh: const Color(0xFF2C2824),
            surfaceContainerHighest: const Color(0xFF35302B),
            outlineVariant: const Color(0xFF302C28),
          ),
        );

      case AppThemePreset.calmSlateMint:
        final base = ColorScheme.fromSeed(
          seedColor: const Color(0xFF0D7A6F),
          brightness: Brightness.dark,
        );
        return _PresetPalette(
          scaffoldBg: const Color(0xFF0B1117),
          financeColors: FinanceColors.dark,
          scheme: base.copyWith(
            primary: const Color(0xFF2DD4BF),
            onPrimary: const Color(0xFF042F2E),
            primaryContainer: const Color(0xFF123532),
            onPrimaryContainer: const Color(0xFF99F6E4),
            tertiary: const Color(0xFF34D399),
            error: const Color(0xFFF87171),
            onSurface: const Color(0xFFF1F5F9),
            onSurfaceVariant: const Color(0xFF94A3B8),
            surface: const Color(0xFF131B23),
            surfaceContainerLowest: const Color(0xFF0B1117),
            surfaceContainerLow: const Color(0xFF131B23),
            surfaceContainer: const Color(0xFF18222C),
            surfaceContainerHigh: const Color(0xFF1E2A36),
            surfaceContainerHighest: const Color(0xFF243240),
            outlineVariant: const Color(0xFF22303C),
          ),
        );
    }
  }

  static ThemeData _buildTheme(_PresetPalette palette) {
    final scheme = palette.scheme;
    final scaffoldBg = palette.scaffoldBg;
    final isDark = scheme.brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      extensions: [palette.financeColors],
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: InkRipple.splashFactory,
      textTheme: const TextTheme(
        headlineSmall: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          height: 1.15,
          letterSpacing: -0.4,
        ),
        titleLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          height: 1.2,
          letterSpacing: -0.25,
        ),
        titleMedium: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
          letterSpacing: -0.1,
        ),
        titleSmall: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
        bodyLarge: TextStyle(fontSize: 14.5, height: 1.3),
        bodyMedium: TextStyle(fontSize: 13, height: 1.3),
        bodySmall: TextStyle(fontSize: 12, height: 1.25),
        labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 1.15,
          letterSpacing: 0.1,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 48,
        titleSpacing: 14,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          height: 1.2,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isDark ? 0.8 : 0.75),
          ),
        ),
        surfaceTintColor: Colors.transparent,
        clipBehavior: Clip.antiAlias,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: scheme.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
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
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(44, 42),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(36, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 1.5,
        extendedPadding: const EdgeInsets.symmetric(horizontal: 14),
        shape: const StadiumBorder(),
      ),
      dividerTheme: DividerThemeData(
        thickness: 0.75,
        color: scheme.outlineVariant.withValues(alpha: isDark ? 0.85 : 0.75),
        space: 0.75,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        borderRadius: BorderRadius.circular(999),
        linearTrackColor: scheme.surfaceContainerHighest,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 62,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.2 : 0.12),
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: scheme.primary, size: 21);
          }
          return IconThemeData(color: scheme.onSurfaceVariant, size: 21);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: scheme.primary,
              fontSize: 11,
              height: 1.05,
              fontWeight: FontWeight.w700,
            );
          }
          return TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11,
            height: 1.05,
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
