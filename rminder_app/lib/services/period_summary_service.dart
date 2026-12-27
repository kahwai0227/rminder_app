import '../models/models.dart' as models;
import '../utils/formatters.dart';
import '../widgets/charts.dart';
import 'overview_input_selector_service.dart';
import 'overview_metrics_service.dart';

enum AttentionSeverity { info, warning, error }

class AttentionItem {
  final String id;
  final String message;
  final AttentionSeverity severity;
  final String? actionLabel;
  final String? actionType; // 'assign', 'adjust_category', 'review_budget'
  final int? targetCategoryId;

  const AttentionItem({
    required this.id,
    required this.message,
    required this.severity,
    this.actionLabel,
    this.actionType,
    this.targetCategoryId,
  });
}

class ExpenseCategorySummary {
  final int categoryId;
  final String name;
  final double limit;
  final double spent;

  double get remaining => limit - spent;
  double get progress => limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
  int get percentUsed => limit > 0 ? ((spent / limit) * 100).round() : 0;
  bool get isOverBudget => spent - limit > 0.01;
  bool get isNearLimit => !isOverBudget && limit > 0 && (spent / limit) >= 0.85;
  double get overage => (spent - limit).clamp(0.0, double.infinity);

  const ExpenseCategorySummary({
    required this.categoryId,
    required this.name,
    required this.limit,
    required this.spent,
  });
}

enum SavingsPaceStatus { reached, ahead, onPace, behind, noPlan }

class SavingsFundSummary {
  final int fundId;
  final int? categoryId;
  final String name;
  final double balance;
  final double targetAmount;
  final double monthlyPlan;
  final double effectiveMonthlyPlan;
  final double contributedThisPeriod;
  final int? estimatedMonthsToGoal; // null if reached or monthlyPlan <= 0
  final SavingsPaceStatus paceStatus;
  final String? milestoneLabel;

  double get remainingToTarget =>
      (targetAmount - balance).clamp(0.0, double.infinity);
  double get progress =>
      targetAmount > 0 ? (balance / targetAmount).clamp(0.0, 1.0) : 0.0;
  double get remainingPlanThisPeriod =>
      (effectiveMonthlyPlan - contributedThisPeriod).clamp(
        0.0,
        double.infinity,
      );
  double get aheadBy =>
      (contributedThisPeriod - effectiveMonthlyPlan).clamp(0.0, double.infinity);

  const SavingsFundSummary({
    required this.fundId,
    required this.categoryId,
    required this.name,
    required this.balance,
    required this.targetAmount,
    required this.monthlyPlan,
    required this.effectiveMonthlyPlan,
    required this.contributedThisPeriod,
    required this.estimatedMonthsToGoal,
    required this.paceStatus,
    this.milestoneLabel,
  });
}

class DebtItemSummary {
  final int liabilityId;
  final int categoryId;
  final String name;
  final double balance;
  final double plannedMin;
  final double paidThisPeriod;
  final bool isArchived;
  final int? estimatedMonthsToPayoff; // ceil(balance / plannedMin)
  final bool isSnowballFocus;
  final double totalPaidEver;

  double get remainingMin =>
      (plannedMin - paidThisPeriod).clamp(0.0, double.infinity);
  double get extraPaid =>
      (paidThisPeriod - plannedMin).clamp(0.0, double.infinity);
  bool get minMet =>
      plannedMin <= 0.005 ? paidThisPeriod > 0 : remainingMin <= 0.005;
  double get minProgress => plannedMin <= 0.005
      ? (paidThisPeriod > 0 ? 1.0 : 0.0)
      : (paidThisPeriod / plannedMin).clamp(0.0, 1.0);
  double get lifetimeProgress {
    final originalEstimate = totalPaidEver + balance;
    return originalEstimate > 0
        ? (totalPaidEver / originalEstimate).clamp(0.0, 1.0)
        : 0.0;
  }

  const DebtItemSummary({
    required this.liabilityId,
    required this.categoryId,
    required this.name,
    required this.balance,
    required this.plannedMin,
    required this.paidThisPeriod,
    required this.isArchived,
    required this.estimatedMonthsToPayoff,
    required this.isSnowballFocus,
    this.totalPaidEver = 0.0,
  });
}

class SnowballProjection {
  final int? totalMonthsWithSnowball;
  final int? totalMonthsMinOnly;
  final int monthsSaved;
  final int? focusLiabilityId;

  const SnowballProjection({
    this.totalMonthsWithSnowball,
    this.totalMonthsMinOnly,
    this.monthsSaved = 0,
    this.focusLiabilityId,
  });
}

class CashflowRatios {
  final double savingsRatePct; // 0..100+
  final double debtRatePct;
  final double expenseRatePct;

  const CashflowRatios({
    required this.savingsRatePct,
    required this.debtRatePct,
    required this.expenseRatePct,
  });
}

class PeriodTrendPoint {
  final DateTime periodStart;
  final double spending;
  final double debtPaid;
  final double savingsContributed;

  const PeriodTrendPoint({
    required this.periodStart,
    required this.spending,
    required this.debtPaid,
    required this.savingsContributed,
  });
}

class PeriodSummary {
  final DateTime periodStart;
  final DateTime periodEndInclusive;
  final bool isClosed;
  final double income;
  final double carryIncome;
  final ZeroBasedBudgetSummary zeroBased;
  final OverviewMetrics expenseMetrics;
  final List<ExpenseCategorySummary> expenses;
  final List<SavingsFundSummary> savings;
  final List<DebtItemSummary> debts;
  final SnowballProjection snowball;
  final List<CategoryBreakdown> allocationBreakdown;
  final CashflowRatios ratios;
  final List<AttentionItem> attentionItems;
  final double? spendDeltaPctVsPrevious;

  double get totalDebtPaid =>
      debts.fold<double>(0.0, (sum, d) => sum + d.paidThisPeriod);
  double get totalSavingsContributed =>
      savings.fold<double>(0.0, (sum, f) => sum + f.contributedThisPeriod);
  double get netCashLeft =>
      income - expenseMetrics.spent - totalDebtPaid - totalSavingsContributed;
  int get overspentCategoryCount =>
      expenses.where((e) => e.isOverBudget).length;
  double get totalExpenseOverage =>
      expenses.fold<double>(0.0, (sum, e) => sum + e.overage);
  int get activeDebtCount => debts.where((d) => !d.isArchived).length;
  int get minimumsMetCount =>
      debts.where((d) => !d.isArchived && d.minMet).length;
  bool get allDebtMinimumsMet =>
      activeDebtCount > 0 && minimumsMetCount == activeDebtCount;

  const PeriodSummary({
    required this.periodStart,
    required this.periodEndInclusive,
    required this.isClosed,
    required this.income,
    required this.carryIncome,
    required this.zeroBased,
    required this.expenseMetrics,
    required this.expenses,
    required this.savings,
    required this.debts,
    required this.snowball,
    required this.allocationBreakdown,
    required this.ratios,
    required this.attentionItems,
    required this.spendDeltaPctVsPrevious,
  });
}

class _SimDebt {
  double balance;
  final double planned;

  _SimDebt({required this.balance, required this.planned});
}

class PeriodSummaryService {
  PeriodSummaryService._();

  static PeriodSummary buildActiveSummary({
    required DateTime periodStart,
    required DateTime periodEndInclusive,
    required List<models.BudgetCategory> categories,
    required List<models.Transaction> transactions,
    required List<models.Liability> liabilities,
    required List<models.SinkingFund> sinkingFunds,
    required List<models.IncomeSource> incomeSources,
    required Map<int, double> paidByLiabilityId,
    required Map<int, double> contributedByFundId,
    double carryIncome = 0.0,
    double? previousPeriodSpending,
    String currencyCode = AppFormatters.defaultCurrencyCode,
  }) {
    final baseIncome = incomeSources.fold<double>(
      0.0,
      (sum, src) => sum + src.amount,
    );
    final safeCarry = carryIncome > 0 ? carryIncome : 0.0;
    final totalIncome = baseIncome + safeCarry;

    final activeLiabs = liabilities.where((l) => !l.isArchived).toList();
    final allDebtCategoryIds = liabilities
        .map((l) => l.budgetCategoryId)
        .toSet();
    final fundCategoryIds = sinkingFunds
        .where((f) => f.budgetCategoryId != null)
        .map((f) => f.budgetCategoryId!)
        .toSet();

    final periodEndExclusive = AppFormatters.dateOnly(
      periodEndInclusive,
    ).add(const Duration(days: 1));

    final selection = selectActiveOverviewSelection(
      categories: categories,
      transactions: transactions,
      liabilities: liabilities,
      sinkingFunds: sinkingFunds,
      periodStart: periodStart,
      periodEndExclusive: periodEndExclusive,
    );

    final expenses = <ExpenseCategorySummary>[];
    for (final cat in selection.categories) {
      final catId = cat.id;
      if (catId == null) continue;
      if (allDebtCategoryIds.contains(catId) ||
          fundCategoryIds.contains(catId)) {
        continue;
      }
      final spent = selection.spentByCategory[catId] ?? 0.0;
      if (!cat.inBudget && spent <= 0.005) continue;
      final effectiveLimit = cat.inBudget
          ? (cat.budgetLimit > 0 ? cat.budgetLimit : 0.0)
          : 0.0;
      expenses.add(
        ExpenseCategorySummary(
          categoryId: catId,
          name: cat.name,
          limit: effectiveLimit,
          spent: spent,
        ),
      );
    }
    _sortExpenses(expenses);

    final expenseMetrics = calculateOverviewMetrics(
      expenses.map((e) => OverviewMetricItem(planned: e.limit, spent: e.spent)),
    );
    final baseCategoryBudget = expenseMetrics.planned;

    // Savings summaries
    final savings = <SavingsFundSummary>[];
    double plannedFunds = 0.0;
    double extraFunds = 0.0;
    double totalSavingsContributed = 0.0;

    for (final fund in sinkingFunds) {
      final fundId = fund.id ?? -1;
      final contributed = fund.id != null
          ? (contributedByFundId[fund.id!] ?? 0.0)
          : 0.0;
      final remainingToTarget = (fund.targetAmount - fund.balance).clamp(
        0.0,
        double.infinity,
      );
      // Reconstruct remaining needed at period start so completing the monthly
      // plan this period registers as onPace rather than prematurely ahead.
      final remainingBeforePeriod = remainingToTarget + contributed;
      final effectiveMonthlyPlan = remainingBeforePeriod <= 0.005
          ? 0.0
          : (fund.monthlyContribution < remainingBeforePeriod
                ? fund.monthlyContribution
                : remainingBeforePeriod);

      final eta = estimateMonthsToGoal(
        balance: fund.balance,
        target: fund.targetAmount,
        monthlyContribution: fund.monthlyContribution,
      );

      final SavingsPaceStatus pace;
      if (fund.targetAmount > 0 && remainingToTarget <= 0.005) {
        pace = SavingsPaceStatus.reached;
      } else if (fund.monthlyContribution <= 0.005) {
        pace = SavingsPaceStatus.noPlan;
      } else if (contributed - effectiveMonthlyPlan > 0.01) {
        pace = SavingsPaceStatus.ahead;
      } else if (effectiveMonthlyPlan - contributed <= 0.01) {
        pace = SavingsPaceStatus.onPace;
      } else {
        pace = SavingsPaceStatus.behind;
      }

      String? milestone;
      if (fund.targetAmount > 0) {
        final pct = fund.balance / fund.targetAmount;
        if (remainingToTarget <= 0.005) {
          milestone = 'Goal reached';
        } else if (pct >= 0.75) {
          milestone = 'Almost there';
        } else if (pct >= 0.50) {
          milestone = 'Halfway';
        }
      }

      final summary = SavingsFundSummary(
        fundId: fundId,
        categoryId: fund.budgetCategoryId,
        name: fund.name,
        balance: fund.balance,
        targetAmount: fund.targetAmount,
        monthlyPlan: fund.monthlyContribution,
        effectiveMonthlyPlan: effectiveMonthlyPlan,
        contributedThisPeriod: contributed,
        estimatedMonthsToGoal: eta,
        paceStatus: pace,
        milestoneLabel: milestone,
      );
      savings.add(summary);
      plannedFunds += effectiveMonthlyPlan;
      extraFunds += summary.aheadBy;
      totalSavingsContributed += contributed;
    }

    // Debt summaries + Snowball projection (active liabilities only — fixes B4)
    final snowball = computeSnowballProjection(activeLiabs);
    final totalPaidEverByCat = <int, double>{};
    for (final t in transactions) {
      if (t.amount > 0 && allDebtCategoryIds.contains(t.categoryId)) {
        totalPaidEverByCat.update(
          t.categoryId,
          (v) => v + t.amount,
          ifAbsent: () => t.amount,
        );
      }
    }

    final debts = <DebtItemSummary>[];
    double plannedDebt = 0.0;
    double extraDebt = 0.0;
    double totalDebtPaid = 0.0;

    for (final liab in activeLiabs) {
      final liabId = liab.id ?? -1;
      final paid = liab.id != null ? (paidByLiabilityId[liab.id!] ?? 0.0) : 0.0;
      final int? eta = liab.balance <= 0.005
          ? 0
          : (liab.planned > 0.005 ? (liab.balance / liab.planned).ceil() : null);
      final isFocus =
          snowball.focusLiabilityId != null &&
          liab.id == snowball.focusLiabilityId;
      final item = DebtItemSummary(
        liabilityId: liabId,
        categoryId: liab.budgetCategoryId,
        name: liab.name,
        balance: liab.balance,
        plannedMin: liab.planned,
        paidThisPeriod: paid,
        isArchived: liab.isArchived,
        estimatedMonthsToPayoff: eta,
        isSnowballFocus: isFocus,
        totalPaidEver: totalPaidEverByCat[liab.budgetCategoryId] ?? 0.0,
      );
      debts.add(item);
      plannedDebt += item.plannedMin;
      extraDebt += item.extraPaid;
      totalDebtPaid += item.paidThisPeriod;
    }

    final zeroBased = calculateZeroBasedBudgetSummary(
      income: totalIncome,
      baseCategoryBudget: baseCategoryBudget,
      plannedDebt: plannedDebt,
      plannedFunds: plannedFunds,
      extraDebt: extraDebt,
      extraFunds: extraFunds,
    );

    final allocationBreakdown = _buildAllocationBreakdown(
      expenses: expenses,
      debts: debts,
      savings: savings,
    );

    final ratios = _computeRatios(
      income: totalIncome,
      expenseSpent: expenseMetrics.spent,
      debtPaid: totalDebtPaid,
      savingsContributed: totalSavingsContributed,
    );

    final attentionItems = _buildAttentionItems(
      zeroBased: zeroBased,
      expenses: expenses,
      currencyCode: currencyCode,
    );

    final spendDeltaPct = _computeSpendDeltaPct(
      currentSpending: expenseMetrics.spent,
      previousPeriodSpending: previousPeriodSpending,
    );

    return PeriodSummary(
      periodStart: periodStart,
      periodEndInclusive: periodEndInclusive,
      isClosed: false,
      income: totalIncome,
      carryIncome: safeCarry,
      zeroBased: zeroBased,
      expenseMetrics: expenseMetrics,
      expenses: expenses,
      savings: savings,
      debts: debts,
      snowball: snowball,
      allocationBreakdown: allocationBreakdown,
      ratios: ratios,
      attentionItems: attentionItems,
      spendDeltaPctVsPrevious: spendDeltaPct,
    );
  }

  static PeriodSummary buildClosedSummary({
    required DateTime periodStart,
    required DateTime periodEndInclusive,
    required double income,
    required Map<int, models.BudgetSnapshot> budgetSnapshots,
    required Map<int, double> spendingSnapshots,
    required List<models.LiabilitySnapshot> liabilitySnapshots,
    required List<models.FundSnapshot> fundSnapshots,
    Map<int, String> fallbackCategoryNames = const {},
    double? previousPeriodSpending,
    String currencyCode = AppFormatters.defaultCurrencyCode,
  }) {
    final debtCategoryIds = liabilitySnapshots
        .map((l) => l.categoryId)
        .toSet();
    final fundCategoryIds = fundSnapshots
        .where((f) => f.categoryId != null)
        .map((f) => f.categoryId!)
        .toSet();

    // Debts strictly from LiabilitySnapshot list (fixes B3)
    final debts = <DebtItemSummary>[];
    double plannedDebt = 0.0;
    double extraDebt = 0.0;
    double totalDebtPaid = 0.0;

    for (final snap in liabilitySnapshots) {
      final item = DebtItemSummary(
        liabilityId: snap.liabilityId,
        categoryId: snap.categoryId,
        name: snap.liabilityName,
        balance: 0.0,
        plannedMin: snap.planned,
        paidThisPeriod: snap.paid,
        isArchived: false,
        estimatedMonthsToPayoff: null,
        isSnowballFocus: false,
      );
      debts.add(item);
      plannedDebt += item.plannedMin;
      extraDebt += item.extraPaid;
      totalDebtPaid += item.paidThisPeriod;
    }

    // Savings strictly from FundSnapshot list (fixes B3)
    final savings = <SavingsFundSummary>[];
    double plannedFunds = 0.0;
    double extraFunds = 0.0;
    double totalSavingsContributed = 0.0;

    for (final snap in fundSnapshots) {
      final SavingsPaceStatus pace;
      if (snap.monthlyContribution <= 0.005) {
        pace = SavingsPaceStatus.noPlan;
      } else if (snap.contributed - snap.monthlyContribution > 0.01) {
        pace = SavingsPaceStatus.ahead;
      } else if (snap.monthlyContribution - snap.contributed <= 0.01) {
        pace = SavingsPaceStatus.onPace;
      } else {
        pace = SavingsPaceStatus.behind;
      }

      final item = SavingsFundSummary(
        fundId: snap.fundId,
        categoryId: snap.categoryId,
        name: snap.fundName,
        balance: snap.contributed,
        targetAmount: snap.monthlyContribution,
        monthlyPlan: snap.monthlyContribution,
        effectiveMonthlyPlan: snap.monthlyContribution,
        contributedThisPeriod: snap.contributed,
        estimatedMonthsToGoal: null,
        paceStatus: pace,
      );
      savings.add(item);
      plannedFunds += item.effectiveMonthlyPlan;
      extraFunds += item.aheadBy;
      totalSavingsContributed += item.contributedThisPeriod;
    }

    // Expenses from snapshots excluding debt & fund categories
    final allExpenseCatIds = <int>{
      ...budgetSnapshots.keys,
      ...spendingSnapshots.keys,
    }..removeWhere(
      (id) => debtCategoryIds.contains(id) || fundCategoryIds.contains(id),
    );

    final expenses = <ExpenseCategorySummary>[];
    for (final catId in allExpenseCatIds) {
      final bSnap = budgetSnapshots[catId];
      final rawLimit = bSnap?.budgetLimit ?? 0.0;
      final limit = rawLimit > 0 ? rawLimit : 0.0;
      final rawSpent = spendingSnapshots[catId] ?? 0.0;
      final spent = rawSpent > 0 ? rawSpent : 0.0;
      if (limit <= 0.005 && spent <= 0.005) continue;
      final name =
          bSnap?.categoryName ??
          fallbackCategoryNames[catId] ??
          'Category $catId';
      expenses.add(
        ExpenseCategorySummary(
          categoryId: catId,
          name: name,
          limit: limit,
          spent: spent,
        ),
      );
    }
    _sortExpenses(expenses);

    final expenseMetrics = calculateOverviewMetrics(
      expenses.map((e) => OverviewMetricItem(planned: e.limit, spent: e.spent)),
    );

    final zeroBased = calculateZeroBasedBudgetSummary(
      income: income,
      baseCategoryBudget: expenseMetrics.planned,
      plannedDebt: plannedDebt,
      plannedFunds: plannedFunds,
      extraDebt: extraDebt,
      extraFunds: extraFunds,
    );

    final allocationBreakdown = _buildAllocationBreakdown(
      expenses: expenses,
      debts: debts,
      savings: savings,
    );

    final ratios = _computeRatios(
      income: income,
      expenseSpent: expenseMetrics.spent,
      debtPaid: totalDebtPaid,
      savingsContributed: totalSavingsContributed,
    );

    final attentionItems = _buildAttentionItems(
      zeroBased: zeroBased,
      expenses: expenses,
      currencyCode: currencyCode,
    );

    final spendDeltaPct = _computeSpendDeltaPct(
      currentSpending: expenseMetrics.spent,
      previousPeriodSpending: previousPeriodSpending,
    );

    return PeriodSummary(
      periodStart: periodStart,
      periodEndInclusive: periodEndInclusive,
      isClosed: true,
      income: income,
      carryIncome: 0.0,
      zeroBased: zeroBased,
      expenseMetrics: expenseMetrics,
      expenses: expenses,
      savings: savings,
      debts: debts,
      snowball: const SnowballProjection(),
      allocationBreakdown: allocationBreakdown,
      ratios: ratios,
      attentionItems: attentionItems,
      spendDeltaPctVsPrevious: spendDeltaPct,
    );
  }

  static SnowballProjection computeSnowballProjection(
    List<models.Liability> activeLiabilities, {
    double extraMonthlyPool = 0.0,
  }) {
    final eligible =
        activeLiabilities
            .where((l) => !l.isArchived && l.balance > 0.005)
            .toList()
          ..sort((a, b) {
            final cmp = a.balance.compareTo(b.balance);
            if (cmp != 0) return cmp;
            return b.planned.compareTo(a.planned);
          });

    if (eligible.isEmpty) {
      return const SnowballProjection();
    }

    final focusId = eligible.first.id;

    // Need a positive monthly minimum on every active debt to compute finite payoff timeline.
    final allHavePlans = eligible.every((l) => l.planned > 0.005);
    if (!allHavePlans) {
      return SnowballProjection(focusLiabilityId: focusId);
    }

    int minOnlyMonths = 0;
    for (final l in eligible) {
      final m = (l.balance / l.planned).ceil();
      if (m > minOnlyMonths) minOnlyMonths = m;
    }

    final extraPool = extraMonthlyPool > 0 ? extraMonthlyPool : 0.0;
    final totalMonthlyBudget =
        eligible.fold<double>(0.0, (sum, l) => sum + l.planned) + extraPool;

    final simDebts = eligible
        .map((l) => _SimDebt(balance: l.balance, planned: l.planned))
        .toList();

    int? snowballMonths;
    const maxMonths = 600;
    for (int month = 1; month <= maxMonths; month++) {
      double paidThisMonth = 0.0;
      for (final d in simDebts) {
        if (d.balance <= 0.005) continue;
        final pay = d.balance < d.planned ? d.balance : d.planned;
        d.balance -= pay;
        paidThisMonth += pay;
      }

      double leftover = totalMonthlyBudget - paidThisMonth;
      for (final d in simDebts) {
        if (leftover <= 0.005) break;
        if (d.balance <= 0.005) continue;
        final extra = d.balance < leftover ? d.balance : leftover;
        d.balance -= extra;
        leftover -= extra;
      }

      if (simDebts.every((d) => d.balance <= 0.005)) {
        snowballMonths = month;
        break;
      }
    }

    final monthsSaved =
        (snowballMonths != null && minOnlyMonths > snowballMonths)
        ? (minOnlyMonths - snowballMonths)
        : 0;

    return SnowballProjection(
      totalMonthsWithSnowball: snowballMonths,
      totalMonthsMinOnly: minOnlyMonths,
      monthsSaved: monthsSaved,
      focusLiabilityId: focusId,
    );
  }

  static int? estimateMonthsToGoal({
    required double balance,
    required double target,
    required double monthlyContribution,
  }) {
    final remaining = target - balance;
    if (remaining <= 0.005) return null;
    if (monthlyContribution <= 0.005) return null;
    return (remaining / monthlyContribution).ceil();
  }

  static int estimateMonthsShavedByExtraPayment({
    required double balance,
    required double monthlyMin,
    required double extraAmount,
  }) {
    if (balance <= 0.005 || monthlyMin <= 0.005 || extraAmount <= 0.005) {
      return 0;
    }
    final currentMonths = (balance / monthlyMin).ceil();
    final remainingBalance = (balance - extraAmount).clamp(
      0.0,
      double.infinity,
    );
    final newMonths = remainingBalance <= 0.005
        ? 0
        : (remainingBalance / monthlyMin).ceil();
    return (currentMonths - newMonths).clamp(0, currentMonths);
  }

  static List<models.Transaction> filterTransactions({
    required List<models.Transaction> transactions,
    required Set<int> debtCategoryIds,
    int? categoryId,
    bool hideDebt = false,
    DateTime? singleDate,
    DateTime? startDate,
    DateTime? endDate,
    double? minAmount,
    double? maxAmount,
  }) {
    final rangeStart = startDate != null
        ? AppFormatters.dateOnly(startDate)
        : null;
    final rangeEndExclusive = endDate != null
        ? AppFormatters.dateOnly(endDate).add(const Duration(days: 1))
        : null;

    final filtered = <models.Transaction>[];
    for (final txn in transactions) {
      if (categoryId != null && txn.categoryId != categoryId) continue;
      if (hideDebt && debtCategoryIds.contains(txn.categoryId)) continue;
      if (singleDate != null && !AppFormatters.sameDay(txn.date, singleDate)) {
        continue;
      }
      if (rangeStart != null && txn.date.isBefore(rangeStart)) continue;
      if (rangeEndExclusive != null && !txn.date.isBefore(rangeEndExclusive)) {
        continue;
      }
      final absAmount = txn.amount.abs();
      if (minAmount != null && absAmount < minAmount) continue;
      if (maxAmount != null && absAmount > maxAmount) continue;
      filtered.add(txn);
    }

    filtered.sort((a, b) => b.date.compareTo(a.date));
    return filtered;
  }

  static void _sortExpenses(List<ExpenseCategorySummary> expenses) {
    expenses.sort((a, b) {
      if (a.isOverBudget != b.isOverBudget) {
        return a.isOverBudget ? -1 : 1;
      }
      if (a.isOverBudget && b.isOverBudget) {
        final overCmp = b.overage.compareTo(a.overage);
        if (overCmp != 0) return overCmp;
      }
      final spentCmp = b.spent.compareTo(a.spent);
      if (spentCmp != 0) return spentCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  static List<CategoryBreakdown> _buildAllocationBreakdown({
    required List<ExpenseCategorySummary> expenses,
    required List<DebtItemSummary> debts,
    required List<SavingsFundSummary> savings,
  }) {
    final list = <CategoryBreakdown>[];

    for (final e in expenses) {
      if (e.limit <= 0.005) continue;
      list.add(
        CategoryBreakdown(
          name: e.name,
          spent: e.spent,
          limit: e.limit,
          categoryId: e.categoryId,
        ),
      );
    }

    for (final d in debts) {
      final allocated = d.plannedMin + d.extraPaid;
      if (allocated <= 0.005) continue;
      list.add(
        CategoryBreakdown(
          name: d.name,
          spent: d.paidThisPeriod,
          limit: allocated,
          categoryId: d.categoryId,
        ),
      );
    }

    for (final s in savings) {
      final allocated = s.effectiveMonthlyPlan + s.aheadBy;
      if (allocated <= 0.005) continue;
      list.add(
        CategoryBreakdown(
          name: s.name,
          spent: s.contributedThisPeriod,
          limit: allocated,
          categoryId: s.categoryId,
        ),
      );
    }

    list.sort((a, b) => b.limit.compareTo(a.limit));
    return list;
  }

  static CashflowRatios _computeRatios({
    required double income,
    required double expenseSpent,
    required double debtPaid,
    required double savingsContributed,
  }) {
    if (income <= 0.005) {
      return const CashflowRatios(
        savingsRatePct: 0.0,
        debtRatePct: 0.0,
        expenseRatePct: 0.0,
      );
    }
    return CashflowRatios(
      savingsRatePct: (savingsContributed / income) * 100.0,
      debtRatePct: (debtPaid / income) * 100.0,
      expenseRatePct: (expenseSpent / income) * 100.0,
    );
  }

  static double? _computeSpendDeltaPct({
    required double currentSpending,
    required double? previousPeriodSpending,
  }) {
    if (previousPeriodSpending == null || previousPeriodSpending <= 0.005) {
      return null;
    }
    return ((currentSpending - previousPeriodSpending) /
            previousPeriodSpending) *
        100.0;
  }

  static List<AttentionItem> _buildAttentionItems({
    required ZeroBasedBudgetSummary zeroBased,
    required List<ExpenseCategorySummary> expenses,
    required String currencyCode,
  }) {
    final items = <AttentionItem>[];

    if (zeroBased.isOverAllocated) {
      final overAmt = AppFormatters.formatAmount(
        zeroBased.unallocated.abs(),
        currencyCode: currencyCode,
      );
      items.add(
        AttentionItem(
          id: 'over_allocated',
          message: 'Plan is $overAmt above income',
          severity: AttentionSeverity.warning,
          actionLabel: 'Review plan',
          actionType: 'review_budget',
        ),
      );
    }

    final overspent = expenses.where((e) => e.isOverBudget).toList();
    if (overspent.length == 1) {
      final cat = overspent.first;
      final overAmt = AppFormatters.formatAmount(
        cat.overage,
        currencyCode: currencyCode,
      );
      items.add(
        AttentionItem(
          id: 'overspent_${cat.categoryId}',
          message: '${cat.name} is $overAmt over plan',
          severity: AttentionSeverity.warning,
          actionLabel: 'Adjust',
          actionType: 'adjust_category',
          targetCategoryId: cat.categoryId,
        ),
      );
    } else if (overspent.length > 1) {
      final totalOver = overspent.fold<double>(0.0, (s, e) => s + e.overage);
      final overAmt = AppFormatters.formatAmount(
        totalOver,
        currencyCode: currencyCode,
      );
      items.add(
        AttentionItem(
          id: 'overspent_multi',
          message: '${overspent.length} categories are $overAmt over plan',
          severity: AttentionSeverity.warning,
          actionLabel: 'View',
          actionType: 'review_budget',
        ),
      );
    }

    return items;
  }
}
