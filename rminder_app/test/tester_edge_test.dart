import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:rminder_app/db/rminder_database.dart';
import 'package:rminder_app/main.dart' show MainScreen;
import 'package:rminder_app/models/models.dart' as models;
import 'package:rminder_app/providers/app_state.dart';
import 'package:rminder_app/screens/budget_screen.dart';
import 'package:rminder_app/screens/liability_screen.dart';
import 'package:rminder_app/screens/reports_screen.dart';
import 'package:rminder_app/screens/savings_screen.dart';
import 'package:rminder_app/screens/transaction_screen.dart';
import 'package:rminder_app/services/notification_capture_service.dart';
import 'package:rminder_app/services/period_summary_service.dart';
import 'package:rminder_app/services/transaction_notification_parser.dart';
import 'package:rminder_app/theme/app_theme.dart';
import 'package:rminder_app/utils/currency_input_formatter.dart';
import 'package:rminder_app/utils/formatters.dart';
import 'package:rminder_app/widgets/charts.dart';
import 'package:rminder_app/widgets/compact_cards.dart';
import 'package:rminder_app/widgets/detected_transaction_sheet.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _resetDatabase() async {
  await RMinderDatabase.instance.close();
  final dbDir = await sqflite.getDatabasesPath();
  final dbPath = p.join(dbDir, 'rminder.db');
  for (final suffix in const ['', '-wal', '-shm']) {
    final file = File('$dbPath$suffix');
    if (await file.exists()) {
      await file.delete();
    }
  }
}

void _setPhoneViewport(WidgetTester tester, {Size size = const Size(360, 800)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

TextEditingValue _formatCurrency(
  CurrencyInputFormatter formatter,
  String input, {
  String previous = '',
}) {
  return formatter.formatEditUpdate(
    TextEditingValue(text: previous),
    TextEditingValue(text: input),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await _resetDatabase();
    await NotificationCaptureService.instance.clearAllPending();
    NotificationCaptureService.instance.clearOpenRequest();
  });

  tearDown(() async {
    await NotificationCaptureService.instance.clearAllPending();
    NotificationCaptureService.instance.clearOpenRequest();
    await _resetDatabase();
  });

  group('CurrencyInputFormatter edge cases', () {
    test('handles empty, zero, leading zeros, and incremental digits', () {
      final formatter = CurrencyInputFormatter();

      expect(_formatCurrency(formatter, '').text, '0.00');
      expect(_formatCurrency(formatter, '0').text, '0.00');
      expect(_formatCurrency(formatter, '000000').text, '0.00');
      expect(_formatCurrency(formatter, '5').text, '0.05');
      expect(_formatCurrency(formatter, '00045').text, '0.45');
      expect(_formatCurrency(formatter, '346').text, '3.46');
      expect(_formatCurrency(formatter, '3465').text, '34.65');
    });

    test('strips non-digits, negative signs, symbols, and commas', () {
      final formatter = CurrencyInputFormatter();

      expect(_formatCurrency(formatter, '-500').text, '5.00');
      expect(_formatCurrency(formatter, 'RM 12,345.67abc!').text, '12345.67');
      expect(_formatCurrency(formatter, '---...,,,').text, '0.00');
    });

    test('supports extreme 999999.99 and enforces maxDigits + collapsed end cursor', () {
      final defaultFormatter = CurrencyInputFormatter();
      final maxRes = _formatCurrency(defaultFormatter, '99999999');
      expect(maxRes.text, '999999.99');
      expect(
        maxRes.selection,
        TextSelection.collapsed(offset: maxRes.text.length),
      );
      expect(maxRes.composing, TextRange.empty);

      final bounded = CurrencyInputFormatter(maxDigits: 6);
      // maxDigits + 2 = 8 digits kept (trailing 8 digits of 9-digit input)
      final truncated = _formatCurrency(bounded, '123456789');
      expect(truncated.text, '234567.89');
      expect(truncated.selection.baseOffset, truncated.text.length);
    });
  });

  group('Extreme values (0.00, 999999.99, zero/negative limits)', () {
    test('AppFormatters safely handles 0.00, -0.001, 999999.99, NaN, and Infinity', () {
      expect(AppFormatters.formatAmount(0.0), 'RM 0.00');
      expect(AppFormatters.formatAmount(-0.001), 'RM 0.00');
      expect(AppFormatters.formatAmount(999999.99), 'RM 999,999.99');
      expect(AppFormatters.formatAmount(-999999.99), '-RM 999,999.99');
      expect(AppFormatters.formatAmount(double.nan), 'RM 0.00');
      expect(AppFormatters.formatAmount(double.infinity), 'RM 0.00');
      expect(AppFormatters.formatSigned(0.0, forcePlus: true), 'RM 0.00');
      expect(AppFormatters.formatSigned(999999.99, forcePlus: true), '+RM 999,999.99');
    });

    test('PeriodSummaryService stays finite under RM 0.00, RM 999,999.99, and zero/negative limits', () {
      final now = DateTime(2026, 5, 15);
      final start = DateTime(2026, 5, 1);

      final zeroSummary = PeriodSummaryService.buildActiveSummary(
        periodStart: start,
        periodEndInclusive: now,
        categories: const [
          models.BudgetCategory(
            id: 1,
            name: 'Zero Limit',
            budgetLimit: 0.0,
            spent: 0.0,
            inBudget: true,
          ),
          models.BudgetCategory(
            id: 2,
            name: 'Negative Limit Guard',
            budgetLimit: -50.0,
            spent: 0.0,
            inBudget: true,
          ),
        ],
        transactions: const [],
        liabilities: const [],
        sinkingFunds: const [],
        incomeSources: const [],
        paidByLiabilityId: const {},
        contributedByFundId: const {},
      );

      expect(zeroSummary.income, 0.0);
      expect(zeroSummary.ratios.savingsRatePct, 0.0);
      expect(zeroSummary.ratios.debtRatePct, 0.0);
      expect(zeroSummary.ratios.expenseRatePct, 0.0);
      expect(zeroSummary.expenseMetrics.progress, 0.0);
      for (final e in zeroSummary.expenses) {
        expect(e.progress.isFinite, isTrue);
        expect(e.percentUsed, 0);
      }

      final hugeSummary = PeriodSummaryService.buildActiveSummary(
        periodStart: start,
        periodEndInclusive: now,
        categories: const [
          models.BudgetCategory(
            id: 1,
            name: 'Mega Housing',
            budgetLimit: 999999.99,
            spent: 0.0,
            inBudget: true,
          ),
          models.BudgetCategory(
            id: 2,
            name: 'Debt Cat',
            budgetLimit: 10000.0,
            spent: 0.0,
            inBudget: true,
          ),
          models.BudgetCategory(
            id: 3,
            name: 'Fund Cat',
            budgetLimit: 10000.0,
            spent: 0.0,
            inBudget: true,
          ),
        ],
        transactions: [
          models.Transaction(
            id: 1,
            categoryId: 1,
            amount: 999999.99,
            date: now,
            note: 'Max payment',
          ),
        ],
        liabilities: const [
          models.Liability(
            id: 10,
            name: 'Jumbo Loan',
            balance: 999999.99,
            planned: 10000.0,
            budgetCategoryId: 2,
          ),
        ],
        sinkingFunds: const [
          models.SinkingFund(
            id: 20,
            name: 'Retirement Nest',
            targetAmount: 999999.99,
            balance: 500000.0,
            monthlyContribution: 10000.0,
            budgetCategoryId: 3,
          ),
        ],
        incomeSources: const [
          models.IncomeSource(id: 1, name: 'Windfall', amount: 999999.99),
        ],
        paidByLiabilityId: const {10: 10000.0},
        contributedByFundId: const {20: 10000.0},
      );

      expect(hugeSummary.income, closeTo(999999.99, 0.01));
      expect(hugeSummary.expenseMetrics.spent, closeTo(999999.99, 0.01));
      expect(hugeSummary.expenseMetrics.progress, closeTo(1.0, 0.001));
      expect(hugeSummary.ratios.expenseRatePct.isFinite, isTrue);
      expect(hugeSummary.snowball.totalMonthsWithSnowball, isNotNull);
      expect(hugeSummary.savings.first.estimatedMonthsToGoal, 50);
    });

    testWidgets('Budget, Savings, Liabilities, and Report render RM 999,999.99 without overflow', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      final appState = await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        await db.setActivePeriodStart(DateTime.now().subtract(const Duration(days: 5)));
        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 999999.99),
        );
        final expId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Mega Budget',
            budgetLimit: 999999.99,
            spent: 0,
            inBudget: true,
          ),
        );
        await db.insertTransaction(
          models.Transaction(
            categoryId: expId,
            amount: 999999.99,
            date: DateTime.now(),
            note: 'Big purchase',
          ),
        );
        final fundCatId = await db.ensureSavingsCategory('Mega Fund', monthly: 50000.0);
        await db.insertSinkingFund(
          models.SinkingFund(
            name: 'Mega Fund',
            targetAmount: 999999.99,
            balance: 250000.0,
            monthlyContribution: 50000.0,
            budgetCategoryId: fundCatId,
          ),
        );
        final debtCatId = await db.ensureDebtCategory('Mega Loan', planned: 25000.0);
        await db.insertLiability(
          models.Liability(
            name: 'Mega Loan',
            balance: 999999.99,
            planned: 25000.0,
            budgetCategoryId: debtCatId,
          ),
        );

        final state = AppState();
        await state.loadAllData();
        return state;
      });
      addTearDown(appState!.dispose);

      for (final screen in const <Widget>[
        BudgetPage(),
        SavingsScreen(),
        LiabilitiesPage(),
        ReportingPage(),
      ]) {
        await tester.pumpWidget(
          ChangeNotifierProvider<AppState>.value(
            value: appState,
            child: MaterialApp(theme: AppTheme.light(), home: screen),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('100+ transactions lazy rendering stress test', () {
    testWidgets('TransactionsPage lazily renders 120 transactions across 30 days', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      final appState = await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        final now = DateTime.now();
        await db.setActivePeriodStart(now.subtract(const Duration(days: 35)));
        final catId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Daily Spend',
            budgetLimit: 5000.0,
            spent: 0,
            inBudget: true,
          ),
        );

        for (var dayOffset = 0; dayOffset < 30; dayOffset++) {
          final day = now.subtract(Duration(days: dayOffset));
          for (var j = 0; j < 4; j++) {
            final idx = dayOffset * 4 + j + 1;
            await db.insertTransaction(
              models.Transaction(
                categoryId: catId,
                amount: 10.0 + (idx % 17),
                date: DateTime(day.year, day.month, day.day, 9 + j, 15),
                note: 'Stress entry #$idx',
              ),
            );
          }
        }

        final state = AppState();
        await state.loadAllData();
        return state;
      });
      addTearDown(appState!.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appState,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const TransactionsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('• 120 transactions'), findsOneWidget);

      // Verify lazy rendering via ListView.builder: only visible + cache rows exist in tree.
      final mountedRows = find.byType(CompactListRow).evaluate().length;
      expect(mountedRows, greaterThan(0));
      expect(mountedRows, lessThan(40));

      // Scroll smoothly down the list and verify no layout/runtime exceptions.
      await tester.drag(find.byType(ListView), const Offset(0, -1800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('20+ categories donut chart & legend expand', () {
    testWidgets('BudgetAllocationChart compactHorizontal expands 24 categories cleanly', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      final breakdown = List<CategoryBreakdown>.generate(
        24,
        (i) => CategoryBreakdown(
          categoryId: i + 1,
          name: 'Category ${i + 1}',
          spent: (i + 1) * 15.0,
          limit: (25 - i) * 40.0,
        ),
      );

      CategoryBreakdown? tappedSlice;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: CompactSectionCard(
                child: BudgetAllocationChart(
                  breakdown: breakdown,
                  unallocatedAmount: 250.0,
                  compactHorizontal: true,
                  onSliceTap: (slice) => tappedSlice = slice,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // 24 categories + 1 Unallocated = 25 entries; compact shows 5 -> +20 hidden.
      expect(find.text('Category 1'), findsOneWidget);
      expect(find.text('Category 24'), findsNothing);
      expect(find.text('Show all (+20)'), findsOneWidget);

      await tester.tap(find.text('Show all (+20)'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Show less'), findsOneWidget);
      expect(find.text('Category 24'), findsOneWidget);
      expect(find.text('Unallocated'), findsOneWidget);

      // Tap a legend row and verify real spent & limit pass through.
      await tester.tap(find.text('Category 1'));
      await tester.pumpAndSettle();
      expect(tappedSlice, isNotNull);
      expect(tappedSlice!.name, 'Category 1');
      expect(tappedSlice!.spent, 15.0);
      expect(tappedSlice!.limit, 1000.0);

      // Collapse again.
      await tester.ensureVisible(find.text('Show less'));
      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(find.text('Category 24'), findsNothing);
    });

    testWidgets('BudgetAllocationChart handles empty/zero total and stacked 20+ expand', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: BudgetAllocationChart(
              breakdown: [],
              unallocatedAmount: 0.0,
              compactHorizontal: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No budget allocated yet'), findsOneWidget);

      final breakdown = List<CategoryBreakdown>.generate(
        22,
        (i) => CategoryBreakdown(
          categoryId: i + 1,
          name: 'UltraLongCategoryNameNumber${i + 1}',
          spent: 50.0,
          limit: 100.0,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: BudgetAllocationChart(
                breakdown: breakdown,
                compactHorizontal: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Stacked legend shows 6 by default -> 22 - 6 = 16 more.
      expect(find.text('Show all (16 more)'), findsOneWidget);
      await tester.tap(find.text('Show all (16 more)'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Show less'), findsOneWidget);
    });
  });

  group('Long names overflow resistance', () {
    testWidgets('CompactListRow and primary screens resist overflow with extreme names', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      const longCatName =
          'Supercalifragilisticexpialidocious Everyday Groceries & Dining Out';
      const longFundName =
          'Emergency Reserve & International Sabbatical Travel Sinking Fund';
      const longLiabName =
          'Consolidated National Higher Education Corporation Student Loan';
      const longNote = 'STARBUCKS MALAYSIA SDN BHD KL';

      final appState = await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        await db.setActivePeriodStart(DateTime.now().subtract(const Duration(days: 3)));
        await db.insertIncomeSource(
          const models.IncomeSource(
            name: 'Primary Monthly Engineering Salary & Allowances',
            amount: 50000.0,
          ),
        );
        final catId = await db.insertCategory(
          const models.BudgetCategory(
            name: longCatName,
            budgetLimit: 12000.0,
            spent: 0,
            inBudget: true,
          ),
        );
        await db.insertTransaction(
          models.Transaction(
            categoryId: catId,
            amount: 14500.50,
            date: DateTime.now(),
            note: longNote,
          ),
        );
        final fundCatId = await db.ensureSavingsCategory(longFundName, monthly: 5000.0);
        await db.insertSinkingFund(
          models.SinkingFund(
            name: longFundName,
            targetAmount: 999999.99,
            balance: 760000.0,
            monthlyContribution: 5000.0,
            budgetCategoryId: fundCatId,
          ),
        );
        final debtCatId = await db.ensureDebtCategory(longLiabName, planned: 3000.0);
        await db.insertLiability(
          models.Liability(
            name: longLiabName,
            balance: 999999.99,
            planned: 3000.0,
            budgetCategoryId: debtCatId,
          ),
        );

        final state = AppState();
        await state.loadAllData();
        return state;
      });
      addTearDown(appState!.dispose);

      for (final screen in const <Widget>[
        BudgetPage(),
        TransactionsPage(),
        SavingsScreen(),
        LiabilitiesPage(),
        ReportingPage(),
      ]) {
        await tester.pumpWidget(
          ChangeNotifierProvider<AppState>.value(
            value: appState,
            child: MaterialApp(theme: AppTheme.light(), home: screen),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('Auto-Capture edge cases & DetectedTransactionSheet', () {
    test('deduplicates notifications in same 2-minute window and validates SMS edge cases', () {
      final ts1 = DateTime(2026, 5, 10, 14, 0, 10);
      final ts2 = DateTime(2026, 5, 10, 14, 1, 50);

      final p1 = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Payment Successful',
        text: 'You have paid RM 15.50 to ZUS COFFEE via DuitNow QR.',
        timestamp: ts1,
      );
      final p2 = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Payment Successful',
        text: 'You have paid RM 15.50 to ZUS COFFEE via DuitNow QR.',
        timestamp: ts2,
      );

      expect(p1, isNotNull);
      expect(p2, isNotNull);
      expect(p1!.id, p2!.id);

      // Zero-amount payment must be ignored
      final zeroPay = TransactionNotificationParser.parse(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Payment',
        text: 'You have paid RM 0.00 to TEST.',
      );
      expect(zeroPay, isNull);

      // RM0 telco prefix without decimals stripped cleanly
      final rm0Sms = TransactionNotificationParser.parse(
        packageName: 'com.google.android.apps.messaging',
        title: '66628',
        text: 'RM0 CIMB: RM 42.50 spent at MYDIN.',
        includeSms: true,
      );
      expect(rm0Sms, isNotNull);
      expect(rm0Sms!.amount, 42.50);
      expect(rm0Sms.sourceName, 'CIMB');

      // Large MYR amount with commas parsed accurately
      final largePay = TransactionNotificationParser.parse(
        packageName: 'com.maybank2u.life',
        title: 'MAE Alert',
        text: 'Payment of MYR 999,999.99 to DEVELOPER SDN BHD succeeded.',
      );
      expect(largePay, isNotNull);
      expect(largePay!.amount, 999999.99);

      // includeSms: false rejects bank SMS
      final smsDisabled = TransactionNotificationParser.parse(
        packageName: 'com.google.android.apps.messaging',
        title: 'Maybank',
        text: 'RM0.00 Maybank: Payment of RM32.00 to UNIFI via JomPAY successful.',
        includeSms: false,
      );
      expect(smsDisabled, isNull);

      // suggestedNote caps to 30 chars
      final longDetected = DetectedTransaction(
        id: 'id_long',
        packageName: 'my.com.tngdigital.ewallet',
        sourceName: "Touch 'n Go eWallet",
        amount: 22.0,
        merchant: 'STARBUCKS MALAYSIA SDN BHD PAVILION KL',
        timestamp: DateTime(2026, 5, 10),
        rawTitle: 'Payment',
        rawText: 'Paid RM22.00',
      );
      expect(longDetected.suggestedNote.length, 30);
    });

    test('persists and retrieves merchant memory category lookup', () async {
      final detected = DetectedTransaction(
        id: 'mem_1',
        packageName: 'my.com.tngdigital.ewallet',
        sourceName: "Touch 'n Go eWallet",
        amount: 12.90,
        merchant: 'ZUS COFFEE!',
        timestamp: DateTime(2026, 5, 10, 10, 30),
        rawTitle: 'Payment Successful',
        rawText: 'You have paid RM 12.90 to ZUS COFFEE! via DuitNow QR.',
      );

      expect(
        await NotificationCaptureService.instance.getSuggestedCategoryId(detected),
        isNull,
      );

      await NotificationCaptureService.instance.rememberMerchantCategory(detected, 42);

      // Punctuation/case variations resolve to the same normalized merchantKey.
      final variant = DetectedTransaction(
        id: 'mem_2',
        packageName: 'com.maybank2u.life',
        sourceName: 'Maybank MAE',
        amount: 14.50,
        merchant: 'zus   coffee',
        timestamp: DateTime(2026, 5, 11, 9, 0),
        rawTitle: 'MAE Spend',
        rawText: 'Spent RM14.50 at zus coffee.',
      );
      expect(
        await NotificationCaptureService.instance.getSuggestedCategoryId(variant),
        42,
      );
    });

    testWidgets('DetectedTransactionSheet handles empty categories gracefully', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      final appState = await tester.runAsync(() async {
        final state = AppState();
        await state.loadAllData();
        return state;
      });
      addTearDown(appState!.dispose);

      final detected = NotificationCaptureService.instance.simulateNotification(
        packageName: 'my.com.tngdigital.ewallet',
        title: 'Payment Successful',
        text: 'You have paid RM 12.90 to ZUS COFFEE via DuitNow QR.',
      )!;
      expect(
        NotificationCaptureService.instance.pendingTransactions.value.length,
        1,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appState,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showRecordDetectedTransactionSheet(ctx, detected),
                    child: const Text('Open Detected'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Detected'));
      final openDeadline = DateTime.now().add(const Duration(seconds: 5));
      while (DateTime.now().isBefore(openDeadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 30));
        if (find.text('Record Detected Payment').evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Record Detected Payment'), findsOneWidget);
      expect(
        find.text(
          'No categories found yet. Create a budget category in the Budget tab first.',
        ),
        findsOneWidget,
      );

      // Save Transaction button must be disabled when no categories exist.
      final saveBtn = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Save Transaction'),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );
      expect(saveBtn.onPressed, isNull);

      // Ignore dismisses pending transaction and closes sheet cleanly.
      await tester.tap(find.text('Ignore'));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      expect(find.text('Record Detected Payment'), findsNothing);
      expect(
        NotificationCaptureService.instance.pendingTransactions.value,
        isEmpty,
      );
    });

    testWidgets('DetectedTransactionSheet pre-selects remembered category and saves transaction', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      late int coffeeCatId;
      late DetectedTransaction detected;

      final appState = await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        await db.setActivePeriodStart(DateTime.now().subtract(const Duration(days: 2)));
        await db.insertCategory(
          const models.BudgetCategory(
            name: 'Transport',
            budgetLimit: 300.0,
            spent: 0,
            inBudget: true,
          ),
        );
        coffeeCatId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Coffee',
            budgetLimit: 150.0,
            spent: 0,
            inBudget: true,
          ),
        );

        detected = NotificationCaptureService.instance.simulateNotification(
          packageName: 'my.com.tngdigital.ewallet',
          title: 'Payment Successful',
          text: 'You have paid RM 12.90 to ZUS COFFEE via DuitNow QR.',
        )!;
        await NotificationCaptureService.instance.rememberMerchantCategory(
          detected,
          coffeeCatId,
        );

        final state = AppState();
        await state.loadAllData();
        return state;
      });
      addTearDown(appState!.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appState,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () =>
                        showRecordDetectedTransactionSheet(ctx, detected),
                    child: const Text('Open Detected'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Detected'));
      final openDeadline = DateTime.now().add(const Duration(seconds: 5));
      while (DateTime.now().isBefore(openDeadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 30));
        if (find.text('Record Detected Payment').evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Record Detected Payment'), findsOneWidget);
      expect(find.text('Remembered ✓'), findsOneWidget);
      expect(find.text('12.90'), findsOneWidget);

      await tester.ensureVisible(find.text('Save Transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Transaction'));
      final saveDeadline = DateTime.now().add(const Duration(seconds: 5));
      while (DateTime.now().isBefore(saveDeadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 30));
        if (find.text('Record Detected Payment').evaluate().isEmpty) break;
      }
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Record Detected Payment'), findsNothing);
      expect(find.text('Recorded RM 12.90 in Coffee'), findsOneWidget);
      expect(
        NotificationCaptureService.instance.pendingTransactions.value,
        isEmpty,
      );
      expect(appState.transactions.length, 1);
      expect(appState.transactions.first.categoryId, coffeeCatId);
      expect(appState.transactions.first.amount, closeTo(12.90, 0.001));
    });
  });

  group('Rapid tab switching stress test', () {
    testWidgets('MainScreen handles rapid tab switching without errors', (
      WidgetTester tester,
    ) async {
      _setPhoneViewport(tester);

      final appState = await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        await db.setSetting('user_guide_shown', '1');
        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 4500.0),
        );
        await db.insertCategory(
          const models.BudgetCategory(
            name: 'Food',
            budgetLimit: 800.0,
            spent: 0,
            inBudget: true,
          ),
        );
        final state = AppState();
        await state.loadAllData();
        return state;
      });
      addTearDown(appState!.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appState,
          child: MaterialApp(theme: AppTheme.light(), home: const MainScreen()),
        ),
      );
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      const tabSequence = [
        'Transactions',
        'Savings',
        'Liabilities',
        'Report',
        'Budget',
        'Report',
        'Transactions',
        'Liabilities',
        'Savings',
        'Budget',
      ];

      for (final label in tabSequence) {
        await tester.tap(find.text(label).last);
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Ready to Assign'), findsOneWidget);
    });
  });
}
