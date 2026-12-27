import 'package:flutter_test/flutter_test.dart';
import 'package:rminder_app/models/models.dart' as models;
import 'package:rminder_app/services/period_summary_service.dart';

void main() {
  group('PeriodSummaryService.buildActiveSummary', () {
    test('includes carryIncome (B1), real spent in allocationBreakdown (B2), and excludes archived debts (B4)', () {
      final periodStart = DateTime(2026, 3, 1);
      final periodEnd = DateTime(2026, 3, 20);

      final categories = [
        const models.BudgetCategory(
          id: 1,
          name: 'Food',
          budgetLimit: 600,
          spent: 0,
          inBudget: true,
        ),
        const models.BudgetCategory(
          id: 2,
          name: 'Dining',
          budgetLimit: 200,
          spent: 0,
          inBudget: true,
        ),
        const models.BudgetCategory(
          id: 3,
          name: 'Inactive Old Cat',
          budgetLimit: 999,
          spent: 0,
          inBudget: false,
        ),
        const models.BudgetCategory(
          id: 10,
          name: 'Car Loan',
          budgetLimit: 500,
          spent: 0,
          inBudget: true,
        ),
        const models.BudgetCategory(
          id: 11,
          name: 'Paid Off Card',
          budgetLimit: 300,
          spent: 0,
          inBudget: true,
        ),
        const models.BudgetCategory(
          id: 20,
          name: 'Emergency Fund',
          budgetLimit: 400,
          spent: 0,
          inBudget: true,
        ),
      ];

      final liabilities = [
        const models.Liability(
          id: 100,
          name: 'Car Loan',
          balance: 5000,
          planned: 500,
          budgetCategoryId: 10,
          isArchived: false,
        ),
        const models.Liability(
          id: 101,
          name: 'Paid Off Card',
          balance: 0,
          planned: 300,
          budgetCategoryId: 11,
          isArchived: true,
        ),
      ];

      final funds = [
        const models.SinkingFund(
          id: 200,
          name: 'Emergency Fund',
          targetAmount: 2000,
          balance: 1000,
          monthlyContribution: 400,
          budgetCategoryId: 20,
        ),
      ];

      final incomes = [
        const models.IncomeSource(id: 1, name: 'Salary', amount: 2000),
      ];

      final transactions = [
        models.Transaction(
          id: 1,
          categoryId: 1,
          amount: 350,
          date: DateTime(2026, 3, 5, 12, 0),
        ),
        models.Transaction(
          id: 2,
          categoryId: 2,
          amount: 240, // 40 over budget!
          date: DateTime(2026, 3, 10, 19, 30),
        ),
        models.Transaction(
          id: 3,
          categoryId: 10,
          amount: 500,
          date: DateTime(2026, 3, 12, 9, 0),
        ),
        models.Transaction(
          id: 4,
          categoryId: 20,
          amount: 200, // mid-period partial contribution — NOT an attention warning!
          date: DateTime(2026, 3, 15, 10, 0),
        ),
      ];

      final summary = PeriodSummaryService.buildActiveSummary(
        periodStart: periodStart,
        periodEndInclusive: periodEnd,
        categories: categories,
        transactions: transactions,
        liabilities: liabilities,
        sinkingFunds: funds,
        incomeSources: incomes,
        paidByLiabilityId: const {100: 500, 101: 0},
        contributedByFundId: const {200: 200},
        carryIncome: 250,
        previousPeriodSpending: 500,
        currencyCode: 'MYR',
      );

      // B1: Carry income included in total income
      expect(summary.carryIncome, 250);
      expect(summary.income, 2250);

      // B4: Archived liability excluded from active debts & zero-based plan
      expect(summary.debts.length, 1);
      expect(summary.debts.first.name, 'Car Loan');
      expect(summary.zeroBased.plannedDebt, 500);

      // Inactive category excluded from expenses and baseCategoryBudget (B5)
      expect(summary.expenses.length, 2);
      // Sorted over-budget first: Dining (over by 40) then Food
      expect(summary.expenses.first.name, 'Dining');
      expect(summary.expenses.first.isOverBudget, isTrue);
      expect(summary.expenses.last.name, 'Food');
      expect(summary.zeroBased.baseCategoryBudget, 800);

      // Zero-based math: 2250 - (800 expenses + 500 debt + 400 savings) = 550 unallocated
      expect(summary.zeroBased.plannedTotal, 1700);
      expect(summary.zeroBased.unallocated, 550);

      // B2: allocationBreakdown carries real spent values (not hardcoded 0!)
      final foodSlice = summary.allocationBreakdown.firstWhere(
        (b) => b.name == 'Food',
      );
      expect(foodSlice.spent, 350);
      expect(foodSlice.limit, 600);
      final diningSlice = summary.allocationBreakdown.firstWhere(
        (b) => b.name == 'Dining',
      );
      expect(diningSlice.spent, 240);

      // Ratios: spent=590, debt=500, savings=200 on income=2250
      expect(summary.ratios.expenseRatePct, closeTo(590 / 2250 * 100, 0.01));
      expect(summary.ratios.debtRatePct, closeTo(500 / 2250 * 100, 0.01));
      expect(summary.ratios.savingsRatePct, closeTo(200 / 2250 * 100, 0.01));

      // Period-over-period delta: (590 - 500) / 500 = +18%
      expect(summary.spendDeltaPctVsPrevious, closeTo(18.0, 0.01));

      // Calm attention items: only Dining overspent (NO mid-period savings shortfall, NO unallocated warning!)
      expect(summary.attentionItems.length, 1);
      expect(summary.attentionItems.first.id, 'overspent_2');
      expect(summary.attentionItems.first.message, 'Dining is RM 40.00 over plan');
      expect(summary.attentionItems.first.actionType, 'adjust_category');
      expect(summary.attentionItems.first.targetCategoryId, 2);

      // Savings pace & milestone: balance 1000 / 2000 = Halfway, contributed 200 < 400 -> behind
      expect(summary.savings.single.paceStatus, SavingsPaceStatus.behind);
      expect(summary.savings.single.milestoneLabel, 'Halfway');
      expect(summary.savings.single.estimatedMonthsToGoal, 3); // ceil(1000/400)
    });

    test('savings fund completing monthly plan this period registers as onPace, not ahead', () {
      final summary = PeriodSummaryService.buildActiveSummary(
        periodStart: DateTime(2026, 3, 1),
        periodEndInclusive: DateTime(2026, 3, 15),
        categories: const [],
        transactions: const [],
        liabilities: const [],
        sinkingFunds: const [
          models.SinkingFund(
            id: 1,
            name: 'Vacation',
            targetAmount: 1000,
            balance: 900, // started at 700, contributed 200 this period
            monthlyContribution: 200,
            budgetCategoryId: 50,
          ),
        ],
        incomeSources: const [
          models.IncomeSource(id: 1, name: 'Salary', amount: 1000),
        ],
        paidByLiabilityId: const {},
        contributedByFundId: const {1: 200},
      );

      final fund = summary.savings.single;
      expect(fund.effectiveMonthlyPlan, 200);
      expect(fund.paceStatus, SavingsPaceStatus.onPace);
      expect(fund.milestoneLabel, 'Almost there');
      expect(summary.zeroBased.plannedFunds, 200);
      expect(summary.zeroBased.extraFunds, 0);
    });

    test('zero-minimum debt payment counts toward extraDebt and allocationBreakdown', () {
      final summary = PeriodSummaryService.buildActiveSummary(
        periodStart: DateTime(2026, 3, 1),
        periodEndInclusive: DateTime(2026, 3, 15),
        categories: const [
          models.BudgetCategory(
            id: 10,
            name: 'Family Loan',
            budgetLimit: 0,
            spent: 0,
            inBudget: true,
          ),
        ],
        transactions: const [],
        liabilities: const [
          models.Liability(
            id: 1,
            name: 'Family Loan',
            balance: 1000,
            planned: 0,
            budgetCategoryId: 10,
          ),
        ],
        sinkingFunds: const [],
        incomeSources: const [
          models.IncomeSource(id: 1, name: 'Salary', amount: 1000),
        ],
        paidByLiabilityId: const {1: 250},
        contributedByFundId: const {},
      );

      expect(summary.debts.single.extraPaid, 250);
      expect(summary.zeroBased.plannedDebt, 0);
      expect(summary.zeroBased.extraDebt, 250);
      expect(summary.zeroBased.unallocated, 750);
      expect(
        summary.allocationBreakdown.any(
          (b) => b.name == 'Family Loan' && b.limit == 250 && b.spent == 250,
        ),
        isTrue,
      );
    });
  });

  group('PeriodSummaryService.buildClosedSummary (B2 & B3)', () {
    test('uses FundSnapshot and LiabilitySnapshot strictly, ignoring live data', () {
      final ps = DateTime(2026, 2, 1);
      final summary = PeriodSummaryService.buildClosedSummary(
        periodStart: ps,
        periodEndInclusive: DateTime(2026, 2, 28),
        income: 3000,
        budgetSnapshots: {
          1: models.BudgetSnapshot(
            periodStart: ps,
            categoryId: 1,
            categoryName: 'Groceries',
            budgetLimit: 800,
          ),
          10: models.BudgetSnapshot(
            periodStart: ps,
            categoryId: 10,
            categoryName: 'Archived Loan',
            budgetLimit: 500,
          ),
          20: models.BudgetSnapshot(
            periodStart: ps,
            categoryId: 20,
            categoryName: 'Rainy Day',
            budgetLimit: 400,
          ),
        },
        spendingSnapshots: const {1: 720, 10: 550, 20: 400},
        liabilitySnapshots: [
          models.LiabilitySnapshot(
            periodStart: ps,
            liabilityId: 100,
            liabilityName: 'Archived Loan',
            categoryId: 10,
            planned: 500,
            paid: 550,
          ),
        ],
        fundSnapshots: [
          models.FundSnapshot(
            periodStart: ps,
            fundId: 200,
            fundName: 'Rainy Day',
            categoryId: 20,
            monthlyContribution: 400,
            contributed: 400,
          ),
        ],
      );

      expect(summary.isClosed, isTrue);
      expect(summary.expenses.length, 1);
      expect(summary.expenses.single.name, 'Groceries');
      expect(summary.expenses.single.spent, 720);

      expect(summary.debts.length, 1);
      expect(summary.debts.single.name, 'Archived Loan');
      expect(summary.debts.single.paidThisPeriod, 550);
      expect(summary.debts.single.extraPaid, 50);

      expect(summary.savings.length, 1);
      expect(summary.savings.single.name, 'Rainy Day');
      expect(summary.savings.single.paceStatus, SavingsPaceStatus.onPace);

      // Allocation breakdown carries real snapshot spent values
      final groceriesSlice = summary.allocationBreakdown.firstWhere(
        (b) => b.name == 'Groceries',
      );
      expect(groceriesSlice.spent, 720);
      expect(groceriesSlice.limit, 800);
    });
  });

  group('Debt Snowball & Goal ETA math', () {
    test('computeSnowballProjection identifies smallest balance focus and months saved', () {
      final debts = [
        const models.Liability(
          id: 1,
          name: 'Big Loan',
          balance: 10000,
          planned: 500, // 20 months min-only
          budgetCategoryId: 10,
        ),
        const models.Liability(
          id: 2,
          name: 'Small Card',
          balance: 1000,
          planned: 250, // 4 months min-only -> frees 250/mo for Big Loan!
          budgetCategoryId: 11,
        ),
        const models.Liability(
          id: 3,
          name: 'Archived Paid Off',
          balance: 0,
          planned: 200,
          budgetCategoryId: 12,
          isArchived: true,
        ),
      ];

      final proj = PeriodSummaryService.computeSnowballProjection(debts);
      expect(proj.focusLiabilityId, 2);
      expect(proj.totalMonthsMinOnly, 20);
      expect(proj.totalMonthsWithSnowball, isNotNull);
      expect(proj.totalMonthsWithSnowball!, lessThan(20));
      expect(proj.monthsSaved, greaterThan(0));
      // Exact check: months 1-4 pay 250 on card (cleared) + 500 on loan (bal=8000).
      // Months 5+: pay 750/mo on 8000 -> ceil(8000/750)=11 months -> total 15 months -> saves 5 mo!
      expect(proj.totalMonthsWithSnowball, 15);
      expect(proj.monthsSaved, 5);
    });

    test('estimateMonthsShavedByExtraPayment calculates extra-payment impact', () {
      // Balance 5000, min 500 => 10 months. Paying 1500 extra => balance 3500 => 7 months => shaves 3 mo
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 5000,
          monthlyMin: 500,
          extraAmount: 1500,
        ),
        3,
      );
      // Full payoff shaves all remaining months
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 1200,
          monthlyMin: 400,
          extraAmount: 1200,
        ),
        3,
      );
      // Zero extra shaves 0
      expect(
        PeriodSummaryService.estimateMonthsShavedByExtraPayment(
          balance: 1200,
          monthlyMin: 400,
          extraAmount: 0,
        ),
        0,
      );
    });

    test('estimateMonthsToGoal returns null when reached or no monthly plan', () {
      expect(
        PeriodSummaryService.estimateMonthsToGoal(
          balance: 1000,
          target: 1000,
          monthlyContribution: 200,
        ),
        isNull,
      );
      expect(
        PeriodSummaryService.estimateMonthsToGoal(
          balance: 200,
          target: 1000,
          monthlyContribution: 0,
        ),
        isNull,
      );
      expect(
        PeriodSummaryService.estimateMonthsToGoal(
          balance: 250,
          target: 1000,
          monthlyContribution: 200,
        ),
        4,
      );
    });
  });

  group('PeriodSummaryService.filterTransactions (B6)', () {
    test('endDate is inclusive of transactions logged after midnight on endDate', () {
      final txns = [
        models.Transaction(
          id: 1,
          categoryId: 1,
          amount: 25,
          date: DateTime(2026, 3, 1, 0, 1),
        ),
        models.Transaction(
          id: 2,
          categoryId: 1,
          amount: 40,
          date: DateTime(2026, 3, 15, 23, 59, 59), // late on endDate!
        ),
        models.Transaction(
          id: 3,
          categoryId: 1,
          amount: 50,
          date: DateTime(2026, 3, 16, 0, 0, 1), // next day: excluded
        ),
      ];

      final filtered = PeriodSummaryService.filterTransactions(
        transactions: txns,
        debtCategoryIds: const {},
        startDate: DateTime(2026, 3, 1),
        endDate: DateTime(2026, 3, 15),
      );

      expect(filtered.map((t) => t.id).toList(), [2, 1]);
    });

    test('filters by categoryId, hideDebt, and amount range (including negative withdrawals)', () {
      final txns = [
        models.Transaction(
          id: 1,
          categoryId: 1,
          amount: 30,
          date: DateTime(2026, 3, 5),
        ),
        models.Transaction(
          id: 2,
          categoryId: 10, // debt
          amount: 500,
          date: DateTime(2026, 3, 6),
        ),
        models.Transaction(
          id: 3,
          categoryId: 20, // withdrawal
          amount: -50,
          date: DateTime(2026, 3, 7),
        ),
      ];

      final noDebt = PeriodSummaryService.filterTransactions(
        transactions: txns,
        debtCategoryIds: const {10},
        hideDebt: true,
      );
      expect(noDebt.map((t) => t.id).toList(), [3, 1]);

      final amountFiltered = PeriodSummaryService.filterTransactions(
        transactions: txns,
        debtCategoryIds: const {10},
        minAmount: 40,
        maxAmount: 100,
      );
      expect(amountFiltered.map((t) => t.id).toList(), [3]);
    });
  });

  group('Model safety & value equality (B8)', () {
    test('fromMap converts integer SQLite columns safely to double', () {
      final cat = models.BudgetCategory.fromMap({
        'id': 1,
        'name': 'Recovered',
        'budget_limit': 0,
        'spent': 50,
        'in_budget': 0,
      });
      expect(cat.budgetLimit, 0.0);
      expect(cat.spent, 50.0);
      expect(cat.inBudget, isFalse);

      final txn = models.Transaction.fromMap({
        'id': 2,
        'categoryId': 1,
        'amount': 100,
        'date': '2026-03-01T10:00:00.000',
        'note': null,
      });
      expect(txn.amount, 100.0);

      final inc = models.IncomeSource.fromMap({
        'id': 3,
        'name': 'Bonus',
        'amount': 500,
      });
      expect(inc.amount, 500.0);
    });

    test('copyWith and value equality work cleanly', () {
      const a = models.BudgetCategory(
        id: 1,
        name: 'Food',
        budgetLimit: 500,
        spent: 100,
        inBudget: true,
      );
      final b = a.copyWith(budgetLimit: 600);
      expect(b.budgetLimit, 600);
      expect(b.inBudget, isTrue);
      expect(
        a,
        equals(
          const models.BudgetCategory(
            id: 1,
            name: 'Food',
            budgetLimit: 500,
            spent: 100,
            inBudget: true,
          ),
        ),
      );
      expect(a, isNot(equals(b)));
    });
  });
}
