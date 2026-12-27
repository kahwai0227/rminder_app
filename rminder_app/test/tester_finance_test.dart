import 'package:flutter_test/flutter_test.dart';
import 'package:rminder_app/db/rminder_database.dart';
import 'package:rminder_app/models/models.dart' as models;
import 'package:rminder_app/providers/app_state.dart';
import 'package:rminder_app/services/period_summary_service.dart';
import 'package:rminder_app/utils/formatters.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _resetDatabase() async {
  await RMinderDatabase.instance.close();
  final db = await RMinderDatabase.instance.database;
  const tables = <String>[
    'category_carryovers',
    'fund_snapshots',
    'liability_snapshots',
    'spending_snapshots',
    'income_snapshots',
    'budget_snapshots',
    'extra_payments',
    'transactions',
    'sinking_funds',
    'liabilities',
    'income_sources',
    'closed_months',
    'settings',
    'categories',
  ];
  for (final table in tables) {
    await db.delete(table);
  }
  await RMinderDatabase.instance.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await _resetDatabase();
  });

  tearDown(() async {
    await RMinderDatabase.instance.close();
  });

  group('End-to-end SQLite + AppState + PeriodSummaryService parity', () {
    test(
      'B1: carry-forward income parity between Budget (activePeriodSummary) and Report (summaryForPeriod)',
      () async {
        final db = RMinderDatabase.instance;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final period1Start = today.subtract(const Duration(days: 40));
        final closeAt = today
            .subtract(const Duration(days: 10))
            .add(const Duration(hours: 18));

        final foodId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Food',
            budgetLimit: 1000,
            spent: 0,
            inBudget: true,
          ),
        );
        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 3000),
        );

        await db.closePeriodAtomic(
          periodStart: period1Start,
          closeAt: closeAt,
          nextStart: closeAt,
          action: 'carryIncome',
          totalLeftover: 350.0,
          categories: [
            models.BudgetCategory(
              id: foodId,
              name: 'Food',
              budgetLimit: 1000,
              spent: 0,
              inBudget: true,
            ),
          ],
          incomeSources: const [
            models.IncomeSource(name: 'Salary', amount: 3000),
          ],
          liabilities: const [],
          sinkingFunds: const [],
          spentByCategory: {foodId: 650.0},
          paidByLiabilityId: const {},
          contributedByFundId: const {},
        );

        // Verify canonical carry_income:YYYY-MM-DD setting key written.
        final expectedKey = AppFormatters.carryIncomeKey(closeAt);
        expect(await db.getSetting(expectedKey), '350.00');

        // Log an active-period expense in Period 2.
        await db.insertTransaction(
          models.Transaction(
            categoryId: foodId,
            amount: 200.0,
            date: today.subtract(const Duration(days: 2)),
            note: 'Groceries',
          ),
        );

        final appState = AppState();
        addTearDown(appState.dispose);
        await appState.loadAllData();

        final activeSummary = appState.activePeriodSummary;
        final reportSummary = appState.summaryForPeriod(
          appState.activePeriodStart!,
        );

        expect(appState.activeCarryIncome, closeTo(350.0, 0.001));
        expect(activeSummary.carryIncome, closeTo(350.0, 0.001));
        expect(activeSummary.income, closeTo(3350.0, 0.001));
        expect(activeSummary.zeroBased.income, closeTo(3350.0, 0.001));
        expect(activeSummary.zeroBased.unallocated, closeTo(2350.0, 0.001));
        expect(
          activeSummary.ratios.expenseRatePct,
          closeTo((200.0 / 3350.0) * 100.0, 0.01),
        );

        // Budget and Report consume the identical active PeriodSummary.
        expect(identical(activeSummary, reportSummary), isTrue);
        expect(reportSummary.income, activeSummary.income);
        expect(reportSummary.carryIncome, activeSummary.carryIncome);
        expect(
          reportSummary.zeroBased.unallocated,
          activeSummary.zeroBased.unallocated,
        );
      },
    );

    test(
      'B2 & B3: closed-period snapshots and allocationBreakdown stay immutable after live mutations, renames, and archiving',
      () async {
        final db = RMinderDatabase.instance;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final period1Start = today.subtract(const Duration(days: 40));
        final closeAt = today
            .subtract(const Duration(days: 10))
            .add(const Duration(hours: 18));

        final foodCatId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Food',
            budgetLimit: 600,
            spent: 0,
            inBudget: true,
          ),
        );
        final debtCatId = await db.ensureDebtCategory('Car Loan', planned: 500);
        final liabId = await db.insertLiability(
          models.Liability(
            name: 'Car Loan',
            balance: 4000,
            planned: 500,
            budgetCategoryId: debtCatId,
          ),
        );
        final fundCatId = await db.ensureSavingsCategory(
          'Emergency Fund',
          monthly: 300,
        );
        final fundId = await db.insertSinkingFund(
          models.SinkingFund(
            name: 'Emergency Fund',
            targetAmount: 3000,
            balance: 1000,
            monthlyContribution: 300,
            budgetCategoryId: fundCatId,
          ),
        );
        final salaryId = await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 3000),
        );

        final p1Date = today.subtract(const Duration(days: 20));
        await db.insertTransaction(
          models.Transaction(categoryId: foodCatId, amount: 420, date: p1Date),
        );
        await db.insertTransaction(
          models.Transaction(categoryId: debtCatId, amount: 550, date: p1Date),
        );
        await db.insertTransaction(
          models.Transaction(categoryId: fundCatId, amount: 350, date: p1Date),
        );

        await db.closePeriodAtomic(
          periodStart: period1Start,
          closeAt: closeAt,
          nextStart: closeAt,
          action: 'closeOnly',
          totalLeftover: 180,
          categories: await db.getCategories(),
          incomeSources: await db.getIncomeSources(),
          liabilities: await db.getAllLiabilities(),
          sinkingFunds: await db.getSinkingFunds(),
          spentByCategory: {foodCatId: 420, debtCatId: 550, fundCatId: 350},
          paidByLiabilityId: {liabId: 550},
          contributedByFundId: {fundId: 350},
        );

        // Mutate live entities aggressively AFTER Period 1 is closed.
        await db.updateCategory(
          models.BudgetCategory(
            id: foodCatId,
            name: 'Dining Out',
            budgetLimit: 999,
            spent: 0,
            inBudget: true,
          ),
        );
        await db.updateLiability(
          models.Liability(
            id: liabId,
            name: 'Old Car Loan',
            balance: 0,
            planned: 0,
            budgetCategoryId: debtCatId,
            isArchived: true,
          ),
        );
        await db.updateSinkingFund(
          models.SinkingFund(
            id: fundId,
            name: 'Travel Fund',
            targetAmount: 5000,
            balance: 100,
            monthlyContribution: 50,
            budgetCategoryId: fundCatId,
          ),
        );
        await db.updateIncomeSource(
          models.IncomeSource(id: salaryId, name: 'New Job', amount: 5500),
        );

        // Log new active-period spend so active & closed diverge sharply.
        await db.insertTransaction(
          models.Transaction(
            categoryId: foodCatId,
            amount: 210,
            date: today.subtract(const Duration(days: 1)),
          ),
        );

        final appState = AppState();
        addTearDown(appState.dispose);
        await appState.loadAllData();

        // 1) Active period reflects mutated live data & B2 real spent.
        final active = appState.activePeriodSummary;
        expect(active.isClosed, isFalse);
        expect(active.income, closeTo(5500.0, 0.001));
        expect(active.debts, isEmpty); // archived Car Loan excluded (B4)
        final activeDiningSlice = active.allocationBreakdown.firstWhere(
          (b) => b.name == 'Dining Out',
        );
        expect(activeDiningSlice.limit, closeTo(999.0, 0.001));
        expect(activeDiningSlice.spent, closeTo(210.0, 0.001));

        // Active spend delta vs previous closed period: (210 - 420) / 420 = -50%.
        expect(active.spendDeltaPctVsPrevious, closeTo(-50.0, 0.01));

        // 2) Closed period strictly renders immutable snapshots (B3) + real spent (B2).
        final closed = appState.summaryForPeriod(period1Start);
        expect(closed.isClosed, isTrue);
        expect(closed.income, closeTo(3000.0, 0.001));

        expect(closed.expenses.length, 1);
        expect(closed.expenses.single.name, 'Food');
        expect(closed.expenses.single.limit, closeTo(600.0, 0.001));
        expect(closed.expenses.single.spent, closeTo(420.0, 0.001));

        expect(closed.debts.length, 1);
        expect(closed.debts.single.name, 'Car Loan');
        expect(closed.debts.single.plannedMin, closeTo(500.0, 0.001));
        expect(closed.debts.single.paidThisPeriod, closeTo(550.0, 0.001));
        expect(closed.debts.single.extraPaid, closeTo(50.0, 0.001));

        expect(closed.savings.length, 1);
        expect(closed.savings.single.name, 'Emergency Fund');
        expect(closed.savings.single.monthlyPlan, closeTo(300.0, 0.001));
        expect(
          closed.savings.single.contributedThisPeriod,
          closeTo(350.0, 0.001),
        );
        expect(closed.savings.single.aheadBy, closeTo(50.0, 0.001));
        expect(closed.savings.single.paceStatus, SavingsPaceStatus.ahead);

        // B2 closed allocationBreakdown carries real snapshot spent/paid/contributed.
        final closedFoodSlice = closed.allocationBreakdown.firstWhere(
          (b) => b.name == 'Food',
        );
        expect(closedFoodSlice.spent, closeTo(420.0, 0.001));
        expect(closedFoodSlice.limit, closeTo(600.0, 0.001));

        final closedDebtSlice = closed.allocationBreakdown.firstWhere(
          (b) => b.name == 'Car Loan',
        );
        expect(closedDebtSlice.spent, closeTo(550.0, 0.001));
        expect(closedDebtSlice.limit, closeTo(550.0, 0.001));

        final closedFundSlice = closed.allocationBreakdown.firstWhere(
          (b) => b.name == 'Emergency Fund',
        );
        expect(closedFundSlice.spent, closeTo(350.0, 0.001));
        expect(closedFundSlice.limit, closeTo(350.0, 0.001));

        // Historical Cashflow Ratios from closed snapshots.
        expect(
          closed.ratios.expenseRatePct,
          closeTo((420.0 / 3000.0) * 100.0, 0.01),
        );
        expect(
          closed.ratios.debtRatePct,
          closeTo((550.0 / 3000.0) * 100.0, 0.01),
        );
        expect(
          closed.ratios.savingsRatePct,
          closeTo((350.0 / 3000.0) * 100.0, 0.01),
        );

        // Period trend history orders oldest-first (Period 1 -> Active Period 2).
        final trends = appState.periodTrendHistory(
          selectedStart: appState.activePeriodStart!,
        );
        expect(trends.length, 2);
        expect(trends.first.spending, closeTo(420.0, 0.001));
        expect(trends.first.debtPaid, closeTo(550.0, 0.001));
        expect(trends.first.savingsContributed, closeTo(350.0, 0.001));
        expect(trends.last.spending, closeTo(210.0, 0.001));
      },
    );

    test(
      'B4: archived paid-off liabilities are excluded from active Budget/Liabilities totals, expenses, and snowball',
      () async {
        final db = RMinderDatabase.instance;
        final now = DateTime.now();
        final monthStart = DateTime(now.year, now.month, 1);
        await db.setActivePeriodStart(monthStart);

        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 4000),
        );
        final foodId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Food',
            budgetLimit: 800,
            spent: 0,
            inBudget: true,
          ),
        );
        final activeDebtCat = await db.ensureDebtCategory(
          'PTPTN',
          planned: 300,
        );
        final archivedDebtCat = await db.ensureDebtCategory(
          'Paid Off Card',
          planned: 250,
        );

        final activeLiabId = await db.insertLiability(
          models.Liability(
            name: 'PTPTN',
            balance: 6000,
            planned: 300,
            budgetCategoryId: activeDebtCat,
            isArchived: false,
          ),
        );
        await db.insertLiability(
          models.Liability(
            name: 'Paid Off Card',
            balance: 0,
            planned: 250,
            budgetCategoryId: archivedDebtCat,
            isArchived: true,
          ),
        );

        final appState = AppState();
        addTearDown(appState.dispose);
        await appState.loadAllData();

        expect(appState.activeLiabilities.length, 1);
        expect(appState.archivedLiabilities.length, 1);

        final summary = appState.activePeriodSummary;
        expect(summary.debts.length, 1);
        expect(summary.debts.single.liabilityId, activeLiabId);
        expect(summary.zeroBased.plannedDebt, closeTo(300.0, 0.001));
        // Archived debt category must NOT appear in expenses list either.
        expect(summary.expenses.map((e) => e.categoryId).toList(), [foodId]);
        expect(summary.snowball.focusLiabilityId, activeLiabId);
        // Zero-based: 4000 - (800 food + 300 PTPTN) = 2900 unallocated.
        expect(summary.zeroBased.unallocated, closeTo(2900.0, 0.001));
      },
    );

    test(
      'B5 & B7: category headroom formula matches zeroBased.unallocated + currentLimit, and negative fund withdrawals preserve sign without inflating period contributions',
      () async {
        final db = RMinderDatabase.instance;
        final now = DateTime.now();
        final monthStart = DateTime(now.year, now.month, 1);
        final todayNoon = DateTime(now.year, now.month, now.day, 12, 0);
        await db.setActivePeriodStart(monthStart);

        await db.insertIncomeSource(
          const models.IncomeSource(name: 'Salary', amount: 2500),
        );
        await db.setSetting(AppFormatters.carryIncomeKey(monthStart), '500.00');

        final foodId = await db.insertCategory(
          const models.BudgetCategory(
            name: 'Food',
            budgetLimit: 600,
            spent: 0,
            inBudget: true,
          ),
        );
        await db.insertCategory(
          const models.BudgetCategory(
            name: 'Old Inactive',
            budgetLimit: 700,
            spent: 0,
            inBudget: false,
          ),
        );

        final fundCatId = await db.ensureSavingsCategory(
          'Vacation',
          monthly: 400,
        );
        final fundId = await db.insertSinkingFund(
          models.SinkingFund(
            name: 'Vacation',
            targetAmount: 2000,
            balance: 600,
            monthlyContribution: 400,
            budgetCategoryId: fundCatId,
          ),
        );

        // Contribute RM 500 (RM 100 ahead of RM 400 monthly plan).
        final fund = (await db.getSinkingFunds()).single;
        await db.contributeToFund(fund, 500);

        // Spend RM 150 from fund -> logs negative transaction (-150).
        final updatedFund = (await db.getSinkingFunds()).single;
        final withdrawTxId = await db.spendFromFund(
          updatedFund,
          150,
          note: 'Flight deposit',
        );
        expect(withdrawTxId, greaterThan(0));

        // Simulate editing the withdrawal while preserving negative sign (B7).
        final originalWithdraw = (await db.getTransactions()).firstWhere(
          (t) => t.id == withdrawTxId,
        );
        expect(originalWithdraw.amount, closeTo(-150.0, 0.001));
        await db.updateTransaction(
          originalWithdraw.copyWith(amount: -180.0, date: todayNoon),
        );

        final appState = AppState();
        addTearDown(appState.dispose);
        await appState.loadAllData();

        // Fund balance: 600 + 500 - 180 = 920.
        final fundAfter = appState.sinkingFunds.singleWhere(
          (f) => f.id == fundId,
        );
        expect(fundAfter.balance, closeTo(920.0, 0.001));

        // Period contributions count ONLY positive contributions (500), ignoring -180 withdrawal.
        expect(
          appState.contributedToFundsThisMonth[fundId],
          closeTo(500.0, 0.001),
        );

        final summary = appState.activePeriodSummary;
        // Total income = 2500 + 500 carry = 3000.
        // Assigned = 600 food + 400 fund plan + 100 extra fund = 1100 (inactive 700 excluded!).
        // Unallocated = 1900.
        expect(summary.zeroBased.income, closeTo(3000.0, 0.001));
        expect(summary.zeroBased.baseCategoryBudget, closeTo(600.0, 0.001));
        expect(summary.zeroBased.plannedFunds, closeTo(400.0, 0.001));
        expect(summary.zeroBased.extraFunds, closeTo(100.0, 0.001));
        expect(summary.zeroBased.unallocated, closeTo(1900.0, 0.001));

        // B5 headroom: editing Food (currentLimit 600) => 1900 + 600 = 2500.
        final foodCat = appState.categoryById[foodId]!;
        final editHeadroom =
            summary.zeroBased.unallocated +
            (foodCat.inBudget ? foodCat.budgetLimit : 0.0);
        expect(editHeadroom, closeTo(2500.0, 0.001));

        // B5 headroom: adding a new category (currentLimit 0) => 1900.
        final newCatHeadroom = summary.zeroBased.unallocated + 0.0;
        expect(newCatHeadroom, closeTo(1900.0, 0.001));
      },
    );

    test(
      'Active-period debt payment boundaries exclude prior period and exact-boundary close sweeps',
      () async {
        final db = RMinderDatabase.instance;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final period1Start = today.subtract(const Duration(days: 35));
        final closeAt = today
            .subtract(const Duration(days: 7))
            .add(const Duration(hours: 20));

        final debtCatId = await db.ensureDebtCategory('Home Loan', planned: 800);
        final liabId = await db.insertLiability(
          models.Liability(
            name: 'Home Loan',
            balance: 20000,
            planned: 800,
            budgetCategoryId: debtCatId,
          ),
        );

        // Prior period payment.
        await db.insertTransaction(
          models.Transaction(
            categoryId: debtCatId,
            amount: 800,
            date: today.subtract(const Duration(days: 20)),
            note: 'Debt payment: Home Loan',
          ),
        );

        await db.closePeriodAtomic(
          periodStart: period1Start,
          closeAt: closeAt,
          nextStart: closeAt,
          action: 'payDebt',
          totalLeftover: 450,
          transferCategoryId: debtCatId,
          transferNote: 'Period close payment (Prior) - Home Loan',
          categories: await db.getCategories(),
          incomeSources: const [],
          liabilities: await db.getAllLiabilities(),
          sinkingFunds: const [],
          spentByCategory: {debtCatId: 800},
          paidByLiabilityId: {liabId: 800},
          contributedByFundId: const {},
        );

        // Legacy boundary transfer stamped at exact active periodStart.
        await db.insertTransaction(
          models.Transaction(
            categoryId: debtCatId,
            amount: 100,
            date: closeAt,
            note: 'Period close legacy sweep - Home Loan',
          ),
        );

        // Genuine active-period payment.
        await db.insertTransaction(
          models.Transaction(
            categoryId: debtCatId,
            amount: 350,
            date: today.subtract(const Duration(days: 2)),
            note: 'Debt payment: Home Loan',
          ),
        );

        final appState = AppState();
        addTearDown(appState.dispose);
        await appState.loadAllData();

        expect(appState.paidLiabilitiesThisMonth[liabId], closeTo(350.0, 0.001));
        final debtSummary = appState.activePeriodSummary.debts.single;
        expect(debtSummary.paidThisPeriod, closeTo(350.0, 0.001));
        expect(debtSummary.remainingMin, closeTo(450.0, 0.001));
        expect(debtSummary.minMet, isFalse);
      },
    );
  });

  group('Snowball projection, extra-payment payoff & Savings ETA edge cases', () {
    test('handles empty, all-archived, zero-balance, and zero-minimum lists safely', () {
      final empty = PeriodSummaryService.computeSnowballProjection(const []);
      expect(empty.focusLiabilityId, isNull);
      expect(empty.totalMonthsWithSnowball, isNull);
      expect(empty.totalMonthsMinOnly, isNull);
      expect(empty.monthsSaved, 0);

      final allArchivedOrZero = PeriodSummaryService.computeSnowballProjection(
        const [
          models.Liability(
            id: 1,
            name: 'Done',
            balance: 0,
            planned: 200,
            budgetCategoryId: 10,
            isArchived: false,
          ),
          models.Liability(
            id: 2,
            name: 'Archived',
            balance: 500,
            planned: 100,
            budgetCategoryId: 11,
            isArchived: true,
          ),
        ],
      );
      expect(allArchivedOrZero.focusLiabilityId, isNull);
      expect(allArchivedOrZero.totalMonthsWithSnowball, isNull);

      final missingMin = PeriodSummaryService.computeSnowballProjection(const [
        models.Liability(
          id: 3,
          name: 'Small Zero-Min',
          balance: 400,
          planned: 0,
          budgetCategoryId: 12,
        ),
        models.Liability(
          id: 4,
          name: 'Big Loan',
          balance: 4000,
          planned: 400,
          budgetCategoryId: 13,
        ),
      ]);
      expect(missingMin.focusLiabilityId, 3);
      expect(missingMin.totalMonthsWithSnowball, isNull);
      expect(missingMin.totalMonthsMinOnly, isNull);
      expect(missingMin.monthsSaved, 0);
    });

    test('breaks equal-balance ties by higher planned minimum and supports extraMonthlyPool', () {
      final tied = PeriodSummaryService.computeSnowballProjection(const [
        models.Liability(
          id: 10,
          name: 'Low Min',
          balance: 1000,
          planned: 100,
          budgetCategoryId: 1,
        ),
        models.Liability(
          id: 11,
          name: 'High Min',
          balance: 1000,
          planned: 250,
          budgetCategoryId: 2,
        ),
      ]);
      expect(tied.focusLiabilityId, 11);
      expect(tied.totalMonthsMinOnly, 10);
      expect(tied.totalMonthsWithSnowball, 6);
      expect(tied.monthsSaved, 4);

      final withExtra = PeriodSummaryService.computeSnowballProjection(
        const [
          models.Liability(
            id: 10,
            name: 'Low Min',
            balance: 1000,
            planned: 100,
            budgetCategoryId: 1,
          ),
          models.Liability(
            id: 11,
            name: 'High Min',
            balance: 1000,
            planned: 250,
            budgetCategoryId: 2,
          ),
        ],
        extraMonthlyPool: 150,
      );
      expect(withExtra.totalMonthsWithSnowball, 4);
      expect(withExtra.monthsSaved, 6);
    });

    test('caps simulation safely at 600 months without infinite loop', () {
      final huge = PeriodSummaryService.computeSnowballProjection(const [
        models.Liability(
          id: 99,
          name: 'Huge Debt',
          balance: 1000000,
          planned: 10,
          budgetCategoryId: 1,
        ),
      ]);
      expect(huge.focusLiabilityId, 99);
      expect(huge.totalMonthsMinOnly, 100000);
      expect(huge.totalMonthsWithSnowball, isNull);
      expect(huge.monthsSaved, 0);
    });

    test('estimateMonthsShavedByExtraPayment handles zero, partial, full, and overpayment safely', () {
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 0,
          monthlyMin: 500,
          extraAmount: 200,
        ),
        0,
      );
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 5000,
          monthlyMin: 0,
          extraAmount: 200,
        ),
        0,
      );
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 5000,
          monthlyMin: 500,
          extraAmount: 0,
        ),
        0,
      );
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 5000,
          monthlyMin: 500,
          extraAmount: 1500,
        ),
        3,
      );
      // Overpayment beyond balance shaves all currentMonths (never negative).
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 1200,
          monthlyMin: 500,
          extraAmount: 5000,
        ),
        3,
      );
    });

    test('Savings pace statuses and milestones cover reached, ahead, onPace, behind, and noPlan', () {
      final summary = PeriodSummaryService.buildActiveSummary(
        periodStart: DateTime(2026, 3, 1),
        periodEndInclusive: DateTime(2026, 3, 20),
        categories: const [],
        transactions: const [],
        liabilities: const [],
        sinkingFunds: const [
          models.SinkingFund(
            id: 1,
            name: 'Reached Fund',
            targetAmount: 1000,
            balance: 1000,
            monthlyContribution: 200,
            budgetCategoryId: 101,
          ),
          models.SinkingFund(
            id: 2,
            name: 'Ahead Fund',
            targetAmount: 2000,
            balance: 1500,
            monthlyContribution: 200,
            budgetCategoryId: 102,
          ),
          models.SinkingFund(
            id: 3,
            name: 'OnPace Fund',
            targetAmount: 2000,
            balance: 1000,
            monthlyContribution: 200,
            budgetCategoryId: 103,
          ),
          models.SinkingFund(
            id: 4,
            name: 'Behind Fund',
            targetAmount: 2000,
            balance: 400,
            monthlyContribution: 300,
            budgetCategoryId: 104,
          ),
          models.SinkingFund(
            id: 5,
            name: 'NoPlan Fund',
            targetAmount: 2000,
            balance: 200,
            monthlyContribution: 0,
            budgetCategoryId: 105,
          ),
        ],
        incomeSources: const [
          models.IncomeSource(id: 1, name: 'Salary', amount: 3000),
        ],
        paidByLiabilityId: const {},
        contributedByFundId: const {1: 0, 2: 350, 3: 200, 4: 100, 5: 50},
      );

      final byId = {for (final f in summary.savings) f.fundId: f};
      expect(byId[1]!.paceStatus, SavingsPaceStatus.reached);
      expect(byId[1]!.milestoneLabel, 'Goal reached');
      expect(byId[1]!.estimatedMonthsToGoal, isNull);

      expect(byId[2]!.paceStatus, SavingsPaceStatus.ahead);
      expect(byId[2]!.milestoneLabel, 'Almost there');
      expect(byId[2]!.aheadBy, closeTo(150.0, 0.001));
      expect(byId[2]!.estimatedMonthsToGoal, 3);

      expect(byId[3]!.paceStatus, SavingsPaceStatus.onPace);
      expect(byId[3]!.milestoneLabel, 'Halfway');
      expect(byId[3]!.estimatedMonthsToGoal, 5);

      expect(byId[4]!.paceStatus, SavingsPaceStatus.behind);
      expect(byId[4]!.milestoneLabel, isNull);
      expect(byId[4]!.remainingPlanThisPeriod, closeTo(200.0, 0.001));
      expect(byId[4]!.estimatedMonthsToGoal, 6);

      expect(byId[5]!.paceStatus, SavingsPaceStatus.noPlan);
      expect(byId[5]!.estimatedMonthsToGoal, isNull);
    });
  });

  group('Zero-income ratio safety, spend delta, B6 filter & B11 formatters', () {
    test('zero income and negative carryIncome produce finite 0.0 ratios without NaN or Infinity', () {
      final summary = PeriodSummaryService.buildActiveSummary(
        periodStart: DateTime(2026, 3, 1),
        periodEndInclusive: DateTime(2026, 3, 15),
        categories: const [
          models.BudgetCategory(
            id: 1,
            name: 'Food',
            budgetLimit: 500,
            spent: 0,
            inBudget: true,
          ),
        ],
        transactions: [
          models.Transaction(
            id: 1,
            categoryId: 1,
            amount: 120,
            date: DateTime(2026, 3, 5),
          ),
        ],
        liabilities: const [],
        sinkingFunds: const [],
        incomeSources: const [],
        paidByLiabilityId: const {},
        contributedByFundId: const {},
        carryIncome: -100,
        previousPeriodSpending: 0.0,
      );

      expect(summary.carryIncome, 0.0);
      expect(summary.income, 0.0);
      expect(summary.ratios.savingsRatePct, 0.0);
      expect(summary.ratios.debtRatePct, 0.0);
      expect(summary.ratios.expenseRatePct, 0.0);
      expect(summary.ratios.savingsRatePct.isFinite, isTrue);
      expect(summary.ratios.debtRatePct.isFinite, isTrue);
      expect(summary.ratios.expenseRatePct.isFinite, isTrue);
      expect(summary.spendDeltaPctVsPrevious, isNull);
      expect(summary.netCashLeft, closeTo(-120.0, 0.001));
    });

    test('B6: filterTransactions includes endDate up to 23:59:59.999 and excludes next day 00:00:00', () {
      final txns = [
        models.Transaction(
          id: 1,
          categoryId: 1,
          amount: 10,
          date: DateTime(2026, 4, 1, 0, 0, 0),
        ),
        models.Transaction(
          id: 2,
          categoryId: 1,
          amount: 20,
          date: DateTime(2026, 4, 30, 23, 59, 59, 999),
        ),
        models.Transaction(
          id: 3,
          categoryId: 1,
          amount: 30,
          date: DateTime(2026, 5, 1, 0, 0, 0),
        ),
        models.Transaction(
          id: 4,
          categoryId: 1,
          amount: 40,
          date: DateTime(2026, 3, 31, 23, 59, 59),
        ),
      ];

      final filtered = PeriodSummaryService.filterTransactions(
        transactions: txns,
        debtCategoryIds: const {},
        startDate: DateTime(2026, 4, 1, 14, 30),
        endDate: DateTime(2026, 4, 30, 8, 0),
      );
      expect(filtered.map((t) => t.id).toList(), [2, 1]);
    });

    test('B11: AppFormatters defaults to MYR, normalizes -0.00, and formats canonical carryIncomeKey', () {
      expect(AppFormatters.defaultCurrencyCode, 'MYR');
      expect(AppFormatters.formatAmount(1250.5), 'RM 1,250.50');
      expect(AppFormatters.formatAmount(-0.001), 'RM 0.00');
      expect(AppFormatters.formatSigned(-0.001, forcePlus: true), 'RM 0.00');
      expect(AppFormatters.formatAmount(500, currencyCode: 'INR'), '₹500.00');
      expect(AppFormatters.formatAmount(500, currencyCode: 'SGD'), 'S\$500.00');
      expect(
        AppFormatters.carryIncomeKey(DateTime(2026, 3, 5, 19, 45)),
        'carry_income:2026-03-05',
      );
    });
  });
}
