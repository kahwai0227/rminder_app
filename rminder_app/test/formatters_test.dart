import 'package:flutter_test/flutter_test.dart';
import 'package:rminder_app/utils/formatters.dart';

void main() {
  group('AppFormatters currency lookup & prefix', () {
    test('defaults to MYR (RM) for null, empty, or unknown codes', () {
      expect(AppFormatters.currencyForCode(null).code, 'MYR');
      expect(AppFormatters.currencyForCode('').code, 'MYR');
      expect(AppFormatters.currencyForCode('UNKNOWN').code, 'MYR');
      expect(AppFormatters.currencyForCode('MYR').symbol, 'RM');
      expect(AppFormatters.currencyForCode('myr').code, 'MYR');
      expect(AppFormatters.currencyForCode('RM').code, 'MYR');
    });

    test('supports all 6 configured currencies', () {
      expect(AppFormatters.currencyForCode('MYR').symbol, 'RM');
      expect(AppFormatters.currencyForCode('SGD').symbol, 'S\$');
      expect(AppFormatters.currencyForCode('USD').symbol, '\$');
      expect(AppFormatters.currencyForCode('INR').symbol, '₹');
      expect(AppFormatters.currencyForCode('GBP').symbol, '£');
      expect(AppFormatters.currencyForCode('EUR').symbol, '€');
    });

    test('inputPrefix always includes trailing space', () {
      expect(AppFormatters.inputPrefix('MYR'), 'RM ');
      expect(AppFormatters.inputPrefix('INR'), '₹ ');
      expect(AppFormatters.inputPrefix('USD'), '\$ ');
      expect(AppFormatters.inputPrefix('SGD'), 'S\$ ');
    });
  });

  group('AppFormatters.formatAmount', () {
    test('formats MYR with space and thousands separators', () {
      expect(AppFormatters.formatAmount(0), 'RM 0.00');
      expect(AppFormatters.formatAmount(12.5), 'RM 12.50');
      expect(AppFormatters.formatAmount(1250), 'RM 1,250.00');
      expect(AppFormatters.formatAmount(1234567.89), 'RM 1,234,567.89');
      expect(AppFormatters.formatAmount(1250, decimals: 0), 'RM 1,250');
    });

    test('omits space for single-char and S\$ currencies', () {
      expect(
        AppFormatters.formatAmount(1250, currencyCode: 'SGD'),
        'S\$1,250.00',
      );
      expect(
        AppFormatters.formatAmount(1250, currencyCode: 'USD'),
        '\$1,250.00',
      );
      expect(
        AppFormatters.formatAmount(1250, currencyCode: 'INR'),
        '₹1,250.00',
      );
      expect(
        AppFormatters.formatAmount(1250, currencyCode: 'GBP'),
        '£1,250.00',
      );
      expect(
        AppFormatters.formatAmount(1250, currencyCode: 'EUR'),
        '€1,250.00',
      );
    });

    test('places negative sign before currency symbol and avoids -0.00', () {
      expect(AppFormatters.formatAmount(-24.5), '-RM 24.50');
      expect(
        AppFormatters.formatAmount(-24.5, currencyCode: 'INR'),
        '-₹24.50',
      );
      expect(AppFormatters.formatAmount(-0.001), 'RM 0.00');
      expect(AppFormatters.formatAmount(-0.0), 'RM 0.00');
      expect(AppFormatters.formatAmount(-0.1, decimals: 0), 'RM 0');
    });
  });

  group('AppFormatters.formatSigned', () {
    test('formats negative and optional forced positive signs cleanly', () {
      expect(AppFormatters.formatSigned(-12.9), '-RM 12.90');
      expect(AppFormatters.formatSigned(50.0), 'RM 50.00');
      expect(AppFormatters.formatSigned(50.0, forcePlus: true), '+RM 50.00');
      expect(AppFormatters.formatSigned(0.0, forcePlus: true), 'RM 0.00');
      expect(AppFormatters.formatSigned(-0.002, forcePlus: true), 'RM 0.00');
      expect(
        AppFormatters.formatSigned(
          1500.25,
          currencyCode: 'USD',
          forcePlus: true,
        ),
        '+\$1,500.25',
      );
    });
  });

  group('AppFormatters.formatCompact', () {
    test('formats chart axis numbers compactly', () {
      expect(AppFormatters.formatCompact(0), 'RM0');
      expect(AppFormatters.formatCompact(450), 'RM450');
      expect(AppFormatters.formatCompact(1200), 'RM1.2k');
      expect(AppFormatters.formatCompact(2000), 'RM2k');
      expect(AppFormatters.formatCompact(12000), 'RM12k');
      expect(AppFormatters.formatCompact(120000), 'RM120k');
      expect(AppFormatters.formatCompact(999999.99), 'RM1M');
      expect(AppFormatters.formatCompact(1500000), 'RM1.5M');
      expect(AppFormatters.formatCompact(-1500), '-RM1.5k');
      expect(
        AppFormatters.formatCompact(1500, currencyCode: 'SGD'),
        'S\$1.5k',
      );
    });
  });

  group('AppFormatters date & key helpers', () {
    test('carryIncomeKey produces canonical YYYY-MM-DD key (fixes B1)', () {
      expect(
        AppFormatters.carryIncomeKey(DateTime(2026, 3, 5, 14, 30)),
        'carry_income:2026-03-05',
      );
      expect(
        AppFormatters.carryIncomeKey(DateTime(2026, 12, 25)),
        'carry_income:2026-12-25',
      );
    });

    test('formatFriendlyDate handles Today, Yesterday, same-year, and other-year', () {
      final ref = DateTime(2026, 4, 15, 10, 0);
      expect(
        AppFormatters.formatFriendlyDate(DateTime(2026, 4, 15, 22, 15), now: ref),
        'Today',
      );
      expect(
        AppFormatters.formatFriendlyDate(DateTime(2026, 4, 14, 8, 0), now: ref),
        'Yesterday',
      );
      expect(
        AppFormatters.formatFriendlyDate(DateTime(2026, 4, 12), now: ref),
        'Sun, 12 Apr',
      );
      expect(
        AppFormatters.formatFriendlyDate(DateTime(2025, 4, 12), now: ref),
        'Sat, 12 Apr 2025',
      );
    });

    test('formatShortDate, formatMonthYear, formatPeriodRange, formatTimeShort', () {
      expect(AppFormatters.formatShortDate(DateTime(2026, 4, 12)), '12 Apr 26');
      expect(AppFormatters.formatMonthYear(DateTime(2026, 4, 12)), 'Apr 26');
      expect(AppFormatters.formatDayMon(DateTime(2026, 4, 12)), '12 Apr');
      expect(
        AppFormatters.formatDayMon(DateTime(2026, 4, 12), withYear: true),
        '12 Apr 26',
      );
      expect(
        AppFormatters.formatPeriodRange(
          DateTime(2026, 3, 1),
          DateTime(2026, 3, 31),
        ),
        '1 Mar – 31 Mar',
      );
      expect(
        AppFormatters.formatPeriodRange(
          DateTime(2025, 12, 28),
          DateTime(2026, 1, 27),
        ),
        '28 Dec 25 – 27 Jan 26',
      );
      expect(
        AppFormatters.formatTimeShort(DateTime(2026, 4, 12, 9, 5)),
        '12/4 09:05',
      );
      expect(AppFormatters.monthName(1), 'January');
      expect(AppFormatters.monthName(12), 'December');
      expect(AppFormatters.formatMonthsEta(14), '~14 mo');
      expect(AppFormatters.formatMonthsEta(30), '~2.5 yr');
    });
  });
}
