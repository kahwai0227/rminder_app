import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:rminder_app/db/rminder_database.dart';
import 'package:rminder_app/main.dart';
import 'package:rminder_app/models/models.dart' as models;
import 'package:rminder_app/providers/app_state.dart';
import 'package:rminder_app/screens/budget_screen.dart';
import 'package:rminder_app/screens/reports_screen.dart';
import 'package:rminder_app/screens/transaction_screen.dart';
import 'package:rminder_app/theme/app_theme.dart';
import 'package:rminder_app/widgets/sheets/transaction_filter_sheet.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void _configurePhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxAttempts = 50,
  Duration step = const Duration(milliseconds: 50),
}) async {
  for (var i = 0; i < maxAttempts; i++) {
    await tester.runAsync(() => Future<void>.delayed(step));
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) {
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
  }
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpUntilGone(
  WidgetTester tester,
  Finder finder, {
  int maxAttempts = 50,
  Duration step = const Duration(milliseconds: 50),
}) async {
  for (var i = 0; i < maxAttempts; i++) {
    await tester.runAsync(() => Future<void>.delayed(step));
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isEmpty) {
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
  }
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder);
}

Future<void> _unmountApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 60)),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await RMinderDatabase.instance.close();
    final dbDir = await sqflite.getDatabasesPath();
    final dbPath = p.join(dbDir, 'rminder.db');
    for (final file in [
      File(dbPath),
      File('$dbPath-wal'),
      File('$dbPath-shm'),
    ]) {
      if (await file.exists()) await file.delete();
    }
  });

  tearDown(() async {
    await RMinderDatabase.instance.close();
  });

  testWidgets(
    'New user flow: guide skip -> add income -> add category -> quick assign -> quick-log + Undo -> CategoryActionSheet',
    (WidgetTester tester) async {
      _configurePhoneViewport(tester);

      await tester.pumpWidget(const MyApp());

      // First-run User Guide appears automatically and can be skipped cleanly.
      await _pumpUntilFound(tester, find.text('Skip'));
      expect(find.text('Income & Assign'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await _pumpUntilGone(tester, find.text('Income & Assign'));

      // Zero-income onboarding checklist is visible on Budget tab.
      await _pumpUntilFound(tester, find.text('GET STARTED'));
      expect(find.text('0 of 3 done'), findsOneWidget);
      expect(find.text('Add Income →'), findsOneWidget);

      // 1. Add Income via KPI strip CTA.
      await _tapVisible(tester, find.text('Add Income →'));
      await _pumpUntilFound(tester, find.text('Add Income Source'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Source Name'),
        'Salary',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Monthly Amount'),
        '3000.00',
      );
      await _tapVisible(tester, find.widgetWithText(FilledButton, 'Add Income'));
      await _pumpUntilGone(tester, find.text('Add Income Source'));

      await _pumpUntilFound(tester, find.text('Income · RM 3,000.00'));
      // Onboarding checklist remains visible after Step 1 until a category is added.
      expect(find.text('GET STARTED'), findsOneWidget);
      expect(find.text('1 of 3 done'), findsOneWidget);
      expect(find.text('Assign RM 3,000.00 →'), findsOneWidget);

      // 2. Add Expense Category (verifies B5 headroom display).
      await _tapVisible(tester, find.text('Add Category'));
      await _pumpUntilFound(tester, find.text('Add Budget Category'));
      expect(find.text('Available: RM 3,000.00'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'New Category Name'),
        'Food',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Limit Amount'),
        '600.00',
      );
      await _tapVisible(tester, find.text('Add to Budget'));
      await _pumpUntilGone(tester, find.text('Add Budget Category'));

      await _pumpUntilFound(tester, find.text('RM 0.00 / RM 600.00'));
      expect(find.text('GET STARTED'), findsNothing);
      expect(find.text('Assign RM 2,400.00 →'), findsOneWidget);

      // 3. Quick Assign unallocated cash into Food.
      await _tapVisible(tester, find.text('Assign RM 2,400.00 →'));
      await _pumpUntilFound(tester, find.text('Assign Ready Cash'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Amount to Assign'),
        '400.00',
      );
      await tester.pump();
      await _tapVisible(tester, find.text('+ Assign'));
      await _pumpUntilGone(tester, find.text('Assign Ready Cash'));

      await _pumpUntilFound(tester, find.text('RM 0.00 / RM 1,000.00'));
      expect(find.text('Assign RM 2,000.00 →'), findsOneWidget);

      // Let the Quick-Assign confirmation SnackBar auto-dismiss so it does not cover the FAB.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 4. Quick-Log expense from Budget FAB and exercise Undo SnackBar.
      final budgetFab = find.descendant(
        of: find.byType(BudgetPage),
        matching: find.byType(FloatingActionButton),
      );
      await tester.tap(budgetFab);
      await _pumpUntilFound(tester, find.text('Log Transaction'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Amount'),
        '25.50',
      );
      await tester.pump();
      expect(find.text('Food: RM 974.50 left after this'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Note (optional)'),
        'Nasi Lemak',
      );
      await _tapVisible(tester, find.text('Save Transaction'));
      await _pumpUntilGone(tester, find.text('Log Transaction'));

      await _pumpUntilFound(tester, find.text('Undo'));
      expect(find.textContaining('Logged RM 25.50 in Food'), findsOneWidget);
      expect(find.text('RM 25.50 / RM 1,000.00'), findsOneWidget);

      // Tap Undo and confirm transaction is removed and spent resets to RM 0.00.
      await tester.tap(find.text('Undo'));
      await _pumpUntilFound(tester, find.text('RM 0.00 / RM 1,000.00'));

      final txnsAfterUndo = await tester.runAsync(
        () => RMinderDatabase.instance.getTransactions(),
      );
      expect(txnsAfterUndo, isEmpty);

      // 5. Quick-Log expense from CategoryActionSheet.
      await _tapVisible(tester, find.text('Food'));
      await _pumpUntilFound(tester, find.text('Log Expense'));
      await _tapVisible(tester, find.text('Log Expense'));
      await _pumpUntilFound(tester, find.text('Log Transaction'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Amount'),
        '40.00',
      );
      await _tapVisible(tester, find.text('Save Transaction'));
      await _pumpUntilGone(tester, find.text('Log Transaction'));

      await _pumpUntilFound(tester, find.text('RM 40.00 / RM 1,000.00'));
      await _unmountApp(tester);
    },
  );

  testWidgets(
    'Transactions flow: edit txn, edit negative withdrawal preserves minus sign (B7), delete txn, and dismissible filter chips',
    (WidgetTester tester) async {
      _configurePhoneViewport(tester);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        await db.setSetting('user_guide_shown', '1');
        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 4000.0),
        );
        final groceriesId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Groceries',
            budgetLimit: 800.0,
            spent: 0,
            inBudget: true,
          ),
        );
        final fundCatId = await db.ensureSavingsCategory(
          'Emergency',
          monthly: 300.0,
        );
        await db.insertSinkingFund(
          models.SinkingFund(
            name: 'Emergency',
            targetAmount: 5000.0,
            balance: 1000.0,
            monthlyContribution: 300.0,
            budgetCategoryId: fundCatId,
          ),
        );
        // Expense transaction
        await db.insertTransaction(
          models.Transaction(
            categoryId: groceriesId,
            amount: 50.0,
            date: today.add(const Duration(hours: 10)),
            note: 'Supermarket',
          ),
        );
        // Negative sinking fund withdrawal (balance 1000 -> 880)
        await db.insertTransaction(
          models.Transaction(
            categoryId: fundCatId,
            amount: -120.0,
            date: today.add(const Duration(hours: 14)),
            note: 'Car tire',
          ),
        );
        // Earlier expense transaction to test delete flow
        await db.insertTransaction(
          models.Transaction(
            categoryId: groceriesId,
            amount: 20.0,
            date: today.subtract(const Duration(days: 2)).add(
                  const Duration(hours: 9),
                ),
            note: 'Earlier snack',
          ),
        );
      });

      await tester.pumpWidget(const MyApp());
      await _pumpUntilFound(tester, find.text('Income · RM 4,000.00'));

      // Switch to Transactions tab.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Transactions'),
        ),
      );
      await _pumpUntilFound(tester, find.text('• 3 transactions'));

      // 1. Edit regular expense transaction.
      await _tapVisible(tester, find.textContaining('Supermarket'));
      await _pumpUntilFound(tester, find.text('Edit Transaction'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount'),
        '75.00',
      );
      await _tapVisible(tester, find.text('Save Changes'));
      await _pumpUntilGone(tester, find.text('Edit Transaction'));
      await _pumpUntilFound(tester, find.text('-RM 75.00'));

      // 2. Edit negative savings withdrawal -> preserves minus sign (B7).
      await _tapVisible(tester, find.text('Car tire'));
      await _pumpUntilFound(tester, find.text('Edit Transaction'));
      expect(find.text('Savings withdrawal (−)'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

      await tester.enterText(
        find.widgetWithText(TextField, 'Withdrawal amount'),
        '150.00',
      );
      await _tapVisible(tester, find.text('Save Changes'));
      await _pumpUntilGone(tester, find.text('Edit Transaction'));
      await _pumpUntilFound(tester, find.text('-RM 150.00'));

      // Confirm DB stored negative amount and updated fund balance (1000 - 150 = 850).
      final dbCheck = await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        final txns = await db.getTransactions();
        final funds = await db.getSinkingFunds();
        return (txns: txns, funds: funds);
      });
      final editedWithdrawal = dbCheck!.txns.firstWhere(
        (t) => t.note == 'Car tire',
      );
      expect(editedWithdrawal.amount, closeTo(-150.0, 0.001));
      expect(dbCheck.funds.first.balance, closeTo(850.0, 0.001));

      // 3. Delete transaction and confirm list updates.
      await _tapVisible(tester, find.textContaining('Earlier snack'));
      await _pumpUntilFound(tester, find.text('Edit Transaction'));
      await tester.tap(find.byTooltip('Delete transaction'));
      await _pumpUntilFound(tester, find.text('Delete transaction?'));
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await _pumpUntilGone(tester, find.text('Edit Transaction'));

      await _pumpUntilFound(tester, find.text('• 2 transactions'));
      expect(find.textContaining('Earlier snack'), findsNothing);

      // 4. Filter sheet + dismissible filter chips reset cleanly.
      final filterButton = find.descendant(
        of: find.byType(TransactionsPage),
        matching: find.byTooltip('Filter transactions'),
      );
      await tester.tap(filterButton);
      await _pumpUntilFound(tester, find.text('Filter Transactions'));

      await tester.enterText(find.widgetWithText(TextField, 'Min'), '100');
      await _tapVisible(tester, find.text('Hide debt payments'));
      await _tapVisible(tester, find.text('Apply Filters'));
      await _pumpUntilGone(tester, find.text('Filter Transactions'));

      await _pumpUntilFound(tester, find.text('• 1 transaction'));
      expect(find.text('Hide debt'), findsOneWidget);
      expect(find.text('RM 100 – ∞'), findsOneWidget);

      // Dismiss amount chip individually; Hide debt chip remains and both txns return.
      final amountChipDeleteIcon = find.descendant(
        of: find.widgetWithText(InputChip, 'RM 100 – ∞'),
        matching: find.byType(Icon),
      );
      await tester.ensureVisible(amountChipDeleteIcon);
      await tester.pumpAndSettle();
      await tester.tap(amountChipDeleteIcon);
      await tester.pumpAndSettle();

      expect(find.text('RM 100 – ∞'), findsNothing);
      expect(find.text('Hide debt'), findsOneWidget);
      expect(find.text('• 2 transactions'), findsOneWidget);

      // Reset clears all remaining chips.
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(find.text('Hide debt'), findsNothing);
      expect(find.byType(InputChip), findsNothing);

      await _unmountApp(tester);
    },
  );

  test(
    'TransactionFilterState date-range filter includes transactions on endDate (B6)',
    () {
      final txns = [
        models.Transaction(
          id: 1,
          categoryId: 1,
          amount: 10.0,
          date: DateTime(2026, 3, 9, 23, 59, 59),
          note: 'Before start',
        ),
        models.Transaction(
          id: 2,
          categoryId: 1,
          amount: 20.0,
          date: DateTime(2026, 3, 10, 0, 0, 0),
          note: 'On start',
        ),
        models.Transaction(
          id: 3,
          categoryId: 1,
          amount: 30.0,
          date: DateTime(2026, 3, 15, 23, 59, 59),
          note: 'Late on endDate',
        ),
        models.Transaction(
          id: 4,
          categoryId: 1,
          amount: 40.0,
          date: DateTime(2026, 3, 16, 0, 0, 0),
          note: 'After endDate',
        ),
      ];

      final filter = TransactionFilterState(
        dateMode: TransactionDateFilterMode.range,
        startDate: DateTime(2026, 3, 10),
        endDate: DateTime(2026, 3, 15),
      );

      final result = filter.apply(transactions: txns, debtCategoryIds: const {});
      expect(result.map((t) => t.id).toList(), [3, 2]);
    },
  );

  testWidgets(
    'Savings & Liabilities flows: add fund -> Top up plan -> spend -> add liability -> pay min -> pay extra months-shaved preview',
    (WidgetTester tester) async {
      _configurePhoneViewport(tester);

      await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        await db.setSetting('user_guide_shown', '1');
        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 5000.0),
        );
      });

      await tester.pumpWidget(const MyApp());
      await _pumpUntilFound(tester, find.text('Income · RM 5,000.00'));

      // --- Savings Flow ---
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Savings'),
        ),
      );
      await _pumpUntilFound(tester, find.text('No savings funds yet'));

      // 1. Add fund.
      await _tapVisible(tester, find.text('Create your first fund'));
      await _pumpUntilFound(tester, find.text('New Savings Fund'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Fund Name'),
        'Japan Trip',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Target Amount'),
        '2000.00',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Current Balance'),
        '200.00',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Monthly Plan'),
        '300.00',
      );
      await _tapVisible(tester, find.text('Create Fund'));
      await _pumpUntilGone(tester, find.text('New Savings Fund'));

      await _pumpUntilFound(tester, find.text('Japan Trip'));
      expect(find.text('RM 300 left'), findsOneWidget);

      // 2. Contribute using the "Top up plan" chip.
      await _tapVisible(tester, find.text('Japan Trip'));
      await _pumpUntilFound(tester, find.text('Contribute'));
      await _tapVisible(tester, find.text('Contribute'));
      await _pumpUntilFound(tester, find.text('Contribute to Japan Trip'));

      final topUpChip = find.text('Top up plan (RM 300.00)');
      expect(topUpChip, findsOneWidget);

      // Edit to another amount, then tap Top up plan chip and confirm it fills 300.00.
      final contribField = find.widgetWithText(
        TextField,
        'Contribution Amount',
      );
      await tester.enterText(contribField, '100.00');
      await tester.pump();
      await _tapVisible(tester, topUpChip);
      await tester.pump();
      expect(tester.widget<TextField>(contribField).controller?.text, '300.00');

      await _tapVisible(tester, find.text('Confirm Contribution'));
      await _pumpUntilGone(tester, find.text('Contribute to Japan Trip'));

      await _pumpUntilFound(tester, find.text('On pace ✓'));
      expect(find.text('RM 500.00'), findsWidgets);

      // 3. Spend from fund.
      await _tapVisible(tester, find.text('Japan Trip'));
      await _pumpUntilFound(tester, find.text('Spend'));
      await _tapVisible(tester, find.text('Spend'));
      await _pumpUntilFound(tester, find.text('Spend from Japan Trip'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Amount to Spend'),
        '100.00',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Note (optional)'),
        'JR Pass',
      );
      await _tapVisible(tester, find.text('Confirm Withdrawal'));
      await _pumpUntilGone(tester, find.text('Spend from Japan Trip'));

      await _pumpUntilFound(tester, find.text('RM 400.00'));
      expect(find.text('RM 400.00'), findsWidgets);

      // --- Liabilities Flow ---
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Liabilities'),
        ),
      );
      await _pumpUntilFound(tester, find.text('Debt-free! 🎉'));

      // 4. Add liability.
      await _tapVisible(tester, find.text('Add liability'));
      await _pumpUntilFound(tester, find.text('New Liability'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Liability Name'),
        'Car Loan',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Current Balance'),
        '3000.00',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Monthly Min'),
        '500.00',
      );
      await _tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Add Liability'),
      );
      await _pumpUntilGone(tester, find.text('New Liability'));

      await _pumpUntilFound(tester, find.text('Car Loan'));
      expect(find.text('Focus'), findsOneWidget);
      expect(find.text('RM 500 due'), findsOneWidget);

      // 5. Pay minimum.
      await _tapVisible(tester, find.text('Car Loan'));
      await _pumpUntilFound(tester, find.text('Make Payment'));
      await _tapVisible(tester, find.text('Make Payment'));
      await _pumpUntilFound(tester, find.text('Pay Car Loan'));
      expect(find.text('Min due (RM 500.00)'), findsOneWidget);

      await _tapVisible(tester, find.text('Confirm Payment'));
      await _pumpUntilGone(tester, find.text('Pay Car Loan'));

      await _pumpUntilFound(tester, find.text('Min met ✓'));
      expect(find.text('RM 2,500.00'), findsWidgets);

      // 6. Pay extra with live months-shaved preview (2500 / 500 = 5 mo -> 1500 / 500 = 3 mo => ~2 mo shaved).
      await _tapVisible(tester, find.text('Car Loan'));
      await _pumpUntilFound(tester, find.text('Make Extra Payment'));
      await _tapVisible(tester, find.text('Make Extra Payment'));
      await _pumpUntilFound(tester, find.text('Extra Payment · Car Loan'));

      await tester.enterText(
        find.widgetWithText(TextField, 'Extra Amount'),
        '1000.00',
      );
      await tester.pump();
      expect(
        find.text('Extra RM 1,000 shaves ~2 mo off payoff (excl. interest)'),
        findsOneWidget,
      );

      await _tapVisible(tester, find.text('Confirm Extra Payment'));
      await _pumpUntilGone(tester, find.text('Extra Payment · Car Loan'));

      await _pumpUntilFound(tester, find.text('RM 1,500.00'));
      expect(find.text('RM 1,500.00'), findsWidgets);
      await _unmountApp(tester);
    },
  );

  testWidgets(
    'Navigation & Settings flow: tab state preservation, Report segmented control, and live Theme/Dark/Currency updates',
    (WidgetTester tester) async {
      _configurePhoneViewport(tester);

      final now = DateTime.now();

      await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        await db.setSetting('user_guide_shown', '1');
        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 3000.0),
        );
        final diningId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Dining',
            budgetLimit: 500.0,
            spent: 0,
            inBudget: true,
          ),
        );
        await db.insertTransaction(
          models.Transaction(
            categoryId: diningId,
            amount: 100.0,
            date: now,
            note: 'Lunch',
          ),
        );
        final fundCatId = await db.ensureSavingsCategory(
          'Holiday',
          monthly: 100.0,
        );
        await db.insertSinkingFund(
          models.SinkingFund(
            name: 'Holiday',
            targetAmount: 1000.0,
            balance: 200.0,
            monthlyContribution: 100.0,
            budgetCategoryId: fundCatId,
          ),
        );
        final debtCatId = await db.ensureDebtCategory('Card', planned: 200.0);
        await db.insertLiability(
          models.Liability(
            name: 'Card',
            balance: 1000.0,
            planned: 200.0,
            budgetCategoryId: debtCatId,
          ),
        );
      });

      await tester.pumpWidget(const MyApp());
      await _pumpUntilFound(tester, find.text('Income · RM 3,000.00'));

      // 1. Mutate local tab state on Budget (expand Income bar).
      expect(find.text('Salary'), findsNothing);
      await _tapVisible(tester, find.text('Income · RM 3,000.00'));
      await tester.pumpAndSettle();
      expect(find.text('Salary'), findsOneWidget);

      // 2. Switch to Transactions and apply a filter to verify state preservation.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Transactions'),
        ),
      );
      await _pumpUntilFound(tester, find.text('Activity'));

      final filterButton = find.descendant(
        of: find.byType(TransactionsPage),
        matching: find.byTooltip('Filter transactions'),
      );
      await tester.tap(filterButton);
      await _pumpUntilFound(tester, find.text('Filter Transactions'));
      await _tapVisible(tester, find.text('Hide debt payments'));
      await _tapVisible(tester, find.text('Apply Filters'));
      await _pumpUntilGone(tester, find.text('Filter Transactions'));
      expect(find.text('Hide debt'), findsOneWidget);

      // 3. Switch to Report and test segmented control (Spending | Savings | Debt | Trends).
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Report'),
        ),
      );
      await _pumpUntilFound(tester, find.text('Budget Allocation'));
      expect(find.text('Top Spending'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ReportingPage),
          matching: find.text('Dining'),
        ),
        findsWidgets,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(ReportingPage),
          matching: find.text('Savings'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Savings Contributions'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ReportingPage),
          matching: find.text('Holiday'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(ReportingPage),
          matching: find.text('Debt'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Debt Payments'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ReportingPage),
          matching: find.text('Card'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(ReportingPage),
          matching: find.text('Trends'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Period Comparison'), findsOneWidget);
      expect(
        find.text('Trends unlock after closing periods'),
        findsOneWidget,
      );

      // 4. Switch back to Transactions & Budget -> confirm _LazyIndexedStack preserved state.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Transactions'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hide debt'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Budget'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Salary'), findsOneWidget);

      // 5. Open Settings sheet -> change Theme Preset, Dark Mode, and Currency live.
      final moreButton = find.descendant(
        of: find.byType(BudgetPage),
        matching: find.byTooltip('More'),
      );
      await tester.tap(moreButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Appearance & Currency'));
      await _pumpUntilFound(tester, find.text('Appearance & Settings'));

      await _tapVisible(tester, find.text('Tactile Envelope'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      await _tapVisible(tester, find.text('Dark'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      await _tapVisible(tester, find.text('\$  USD'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      // Dismiss Settings sheet and verify UI updated immediately.
      Navigator.of(tester.element(find.text('Appearance & Settings'))).pop();
      await tester.pumpAndSettle();

      final budgetCtx = tester.element(find.byType(BudgetPage));
      final appState = Provider.of<AppState>(budgetCtx, listen: false);
      expect(appState.themePreset, AppThemePreset.tactileEnvelope);
      expect(appState.themeMode, ThemeMode.dark);
      expect(appState.currencyCode, 'USD');
      expect(Theme.of(budgetCtx).brightness, Brightness.dark);
      expect(find.text('Income · \$3,000.00'), findsOneWidget);

      // Confirm Settings persisted to SQLite.
      final persisted = await tester.runAsync(() async {
        final db = RMinderDatabase.instance;
        return (
          currency: await db.getSetting('currency_code'),
          preset: await db.getSetting('theme_preset'),
          mode: await db.getSetting('theme_mode'),
        );
      });
      expect(persisted!.currency, 'USD');
      expect(
        persisted.preset,
        AppTheme.presetToStorage(AppThemePreset.tactileEnvelope),
      );
      expect(persisted.mode, 'dark');

      await _unmountApp(tester);
    },
  );
}
