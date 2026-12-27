class CurrencyOption {
  final String code;
  final String symbol;
  final String label;
  final bool spaceAfterSymbol;

  const CurrencyOption({
    required this.code,
    required this.symbol,
    required this.label,
    this.spaceAfterSymbol = false,
  });
}

class AppFormatters {
  AppFormatters._();

  static const String defaultCurrencyCode = 'MYR';

  static const List<CurrencyOption> supportedCurrencies = [
    CurrencyOption(
      code: 'MYR',
      symbol: 'RM',
      label: 'Malaysian Ringgit (RM)',
      spaceAfterSymbol: true,
    ),
    CurrencyOption(
      code: 'SGD',
      symbol: 'S\$',
      label: 'Singapore Dollar (S\$)',
    ),
    CurrencyOption(
      code: 'USD',
      symbol: '\$',
      label: 'US Dollar (\$)',
    ),
    CurrencyOption(
      code: 'INR',
      symbol: '₹',
      label: 'Indian Rupee (₹)',
    ),
    CurrencyOption(
      code: 'GBP',
      symbol: '£',
      label: 'British Pound (£)',
    ),
    CurrencyOption(
      code: 'EUR',
      symbol: '€',
      label: 'Euro (€)',
    ),
  ];

  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _shortMonthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const List<String> _shortWeekdayNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static CurrencyOption currencyForCode(String? code) {
    if (code == null || code.trim().isEmpty) {
      return supportedCurrencies.first;
    }
    final normalized = code.trim().toUpperCase();
    for (final option in supportedCurrencies) {
      if (option.code == normalized ||
          option.symbol.toUpperCase() == normalized) {
        return option;
      }
    }
    return supportedCurrencies.first;
  }

  static String inputPrefix(String currencyCode) {
    final option = currencyForCode(currencyCode);
    return '${option.symbol} ';
  }

  static String _addThousandsSeparators(String intPart) {
    if (intPart.length <= 3) return intPart;
    final buffer = StringBuffer();
    final remainder = intPart.length % 3;
    if (remainder > 0) {
      buffer.write(intPart.substring(0, remainder));
      if (intPart.length > remainder) {
        buffer.write(',');
      }
    }
    for (int i = remainder; i < intPart.length; i += 3) {
      buffer.write(intPart.substring(i, i + 3));
      if (i + 3 < intPart.length) {
        buffer.write(',');
      }
    }
    return buffer.toString();
  }

  static String _formatGroupedNumber(double absValue, int decimals) {
    final safeDecimals = decimals < 0 ? 0 : decimals;
    final fixed = absValue.toStringAsFixed(safeDecimals);
    final parts = fixed.split('.');
    final intGrouped = _addThousandsSeparators(parts[0]);
    if (parts.length == 1) return intGrouped;
    return '$intGrouped.${parts[1]}';
  }

  static bool _roundsToZero(double value, int decimals) {
    if (!value.isFinite) return true;
    final safeDecimals = decimals < 0 ? 0 : decimals;
    final fixed = value.abs().toStringAsFixed(safeDecimals);
    for (int i = 0; i < fixed.length; i++) {
      final ch = fixed.codeUnitAt(i);
      if (ch != 48 && ch != 46) return false; // neither '0' nor '.'
    }
    return true;
  }

  /// Formats with thousands separators and [decimals] decimal places:
  /// e.g. `'RM 1,250.00'`, `'-RM 24.00'`, `'₹1,250.00'`.
  static String formatAmount(
    double value, {
    String currencyCode = defaultCurrencyCode,
    int decimals = 2,
  }) {
    final option = currencyForCode(currencyCode);
    final sep = option.spaceAfterSymbol ? ' ' : '';
    final isZero = _roundsToZero(value, decimals);
    final safeVal = isZero ? 0.0 : value;
    final sign = safeVal < 0 ? '-' : '';
    final number = _formatGroupedNumber(safeVal.abs(), decimals);
    return '$sign${option.symbol}$sep$number';
  }

  /// Formats signed amount: `'+RM 50.00'` (when [forcePlus] is true) or `'-RM 12.90'`.
  static String formatSigned(
    double value, {
    String currencyCode = defaultCurrencyCode,
    bool forcePlus = false,
    int decimals = 2,
  }) {
    final option = currencyForCode(currencyCode);
    final sep = option.spaceAfterSymbol ? ' ' : '';
    final isZero = _roundsToZero(value, decimals);
    if (isZero) {
      final number = _formatGroupedNumber(0.0, decimals);
      return '${option.symbol}$sep$number';
    }
    final sign = value < 0 ? '-' : (forcePlus ? '+' : '');
    final number = _formatGroupedNumber(value.abs(), decimals);
    return '$sign${option.symbol}$sep$number';
  }

  /// Compact chart axis format: `'RM1.2k'`, `'RM450'`, `'RM120k'`.
  static String formatCompact(
    double value, {
    String currencyCode = defaultCurrencyCode,
  }) {
    final option = currencyForCode(currencyCode);
    final sym = option.symbol;
    if (!value.isFinite || value.abs() < 0.5) {
      return '${sym}0';
    }
    final sign = value < 0 ? '-' : '';
    final abs = value.abs();

    if (abs >= 999500) {
      final m = abs / 1000000.0;
      final str = m >= 10 ? m.round().toString() : _trimTrailingZero(m);
      return '$sign$sym${str}M';
    }
    if (abs >= 10000) {
      final k = (abs / 1000.0).round();
      return '$sign$sym${k}k';
    }
    if (abs >= 1000) {
      final k = abs / 1000.0;
      return '$sign$sym${_trimTrailingZero(k)}k';
    }
    return '$sign$sym${abs.round()}';
  }

  static String _trimTrailingZero(double v) {
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  /// Formats a payoff/goal ETA in months: `'~14 mo'` or `'~2.5 yr'`.
  static String formatMonthsEta(int months) {
    if (months <= 0) return '0 mo';
    if (months > 24) {
      final years = months / 12.0;
      return '~${_trimTrailingZero(years)} yr';
    }
    return '~$months mo';
  }

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String monthName(int month) {
    final clamped = month.clamp(1, 12);
    return _monthNames[clamped - 1];
  }

  static String shortMonthName(int month) {
    final clamped = month.clamp(1, 12);
    return _shortMonthNames[clamped - 1];
  }

  /// Friendly relative date: `'Today'`, `'Yesterday'`, `'Tue, 12 Apr'`,
  /// or `'Tue, 12 Apr 2025'` when in a different year from [now].
  static String formatFriendlyDate(DateTime d, {DateTime? now}) {
    final ref = dateOnly(now ?? DateTime.now());
    final target = dateOnly(d);
    if (sameDay(target, ref)) return 'Today';
    if (sameDay(target, ref.subtract(const Duration(days: 1)))) {
      return 'Yesterday';
    }
    final weekday = _shortWeekdayNames[(target.weekday - 1).clamp(0, 6)];
    final base = '$weekday, ${target.day} ${shortMonthName(target.month)}';
    if (target.year != ref.year) {
      return '$base ${target.year}';
    }
    return base;
  }

  /// Short date: `'12 Apr 26'`.
  static String formatShortDate(DateTime d) {
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '${d.day} ${shortMonthName(d.month)} $yy';
  }

  /// Month & 2-digit year: `'Apr 26'`.
  static String formatMonthYear(DateTime d) {
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '${shortMonthName(d.month)} $yy';
  }

  /// Day & short month: `'12 Apr'` or `'12 Apr 26'` if [withYear] is true.
  static String formatDayMon(DateTime d, {bool withYear = false}) {
    if (withYear) return formatShortDate(d);
    return '${d.day} ${shortMonthName(d.month)}';
  }

  /// Compact period range: `'1 Mar – 31 Mar'` (includes years when spanning years).
  static String formatPeriodRange(DateTime start, DateTime endInclusive) {
    final spansYear = start.year != endInclusive.year;
    final startStr = formatDayMon(start, withYear: spansYear);
    final endStr = formatDayMon(endInclusive, withYear: spansYear);
    return '$startStr – $endStr';
  }

  /// Short date + 24h time: `'12/4 14:30'`.
  static String formatTimeShort(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month} $hh:$mm';
  }

  /// Single canonical key for carry-forward income in settings table:
  /// `'carry_income:YYYY-MM-DD'`.
  static String carryIncomeKey(DateTime periodStart) {
    final y = periodStart.year.toString().padLeft(4, '0');
    final m = periodStart.month.toString().padLeft(2, '0');
    final d = periodStart.day.toString().padLeft(2, '0');
    return 'carry_income:$y-$m-$d';
  }
}
