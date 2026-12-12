import 'package:flutter/foundation.dart';
import '../db/rminder_database.dart';
import '../models/models.dart' as models;
import '../utils/logger.dart';

/// Global app state managed via Provider.
class AppState extends ChangeNotifier {
  bool _isLoading = false;
  bool get isLoading => _isLoading;
  Future<void>? _inFlightLoad;

  List<models.BudgetCategory> categories = [];
  List<models.Transaction> transactions = [];
  List<models.Liability> liabilities = [];
  List<models.SinkingFund> sinkingFunds = [];
  List<models.IncomeSource> incomeSources = [];

  final Map<int, double> _paidLiabilitiesThisMonth = {};
  Map<int, double> get paidLiabilitiesThisMonth => _paidLiabilitiesThisMonth;

  final Map<int, double> _contributedToFundsThisMonth = {};
  Map<int, double> get contributedToFundsThisMonth =>
      _contributedToFundsThisMonth;

  DateTime? activePeriodStart;

  AppState() {
    loadAllData();
  }

  Future<void> loadAllData() async {
    if (_inFlightLoad != null) {
      return _inFlightLoad!;
    }
    final future = _loadAllDataInternal();
    _inFlightLoad = future;
    try {
      await future;
    } finally {
      _inFlightLoad = null;
    }
  }

  Future<void> _loadAllDataInternal() async {
    _isLoading = true;
    notifyListeners();

    try {
      // First load active period
      await _loadActivePeriod();
      if (activePeriodStart != null) {
        await RMinderDatabase.instance.applyPendingCategoryCarryoversForPeriod(
          activePeriodStart!,
        );
      }

      await Future.wait([
        _loadCategories(),
        _loadTransactions(),
        _loadLiabilities(),
        _loadSinkingFunds(),
        _loadIncomeSources(),
      ]);

      _recomputeLiabilityPaymentsForActivePeriod();
      _recomputeFundContributionsForActivePeriod();
    } catch (e, st) {
      logError(e, st);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadCategories() async {
    categories = await RMinderDatabase.instance.getCategories();
  }

  Future<void> _loadTransactions() async {
    transactions = await RMinderDatabase.instance.getTransactions();
  }

  Future<void> _loadLiabilities() async {
    liabilities = await RMinderDatabase.instance.getAllLiabilities();
  }

  Future<void> _loadSinkingFunds() async {
    sinkingFunds = await RMinderDatabase.instance.getSinkingFunds();
  }

  Future<void> _loadIncomeSources() async {
    incomeSources = await RMinderDatabase.instance.getIncomeSources();
  }

  Future<void> _loadActivePeriod() async {
    activePeriodStart = await RMinderDatabase.instance.getActivePeriodStart();
  }

  DateTime _activePeriodEndExclusive() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
  }

  static bool _isPreviousPeriodCloseTransferAtBoundary(
    models.Transaction t,
    DateTime periodStart,
  ) {
    final note = t.note;
    if (note == null || !note.startsWith('Period close ')) return false;
    return t.date.isAtSameMomentAs(periodStart);
  }

  /// Pure helper to sum debt payments per liability within [periodStart, periodEndExclusive).
  static Map<int, double> computePaidByLiabilityForPeriod({
    required List<models.Liability> liabilities,
    required List<models.Transaction> transactions,
    required DateTime periodStart,
    required DateTime periodEndExclusive,
  }) {
    final result = <int, double>{};
    if (liabilities.isEmpty) return result;

    final paidByCategory = <int, double>{};
    for (final t in transactions) {
      if (t.date.isBefore(periodStart) || !t.date.isBefore(periodEndExclusive)) {
        continue;
      }
      if (_isPreviousPeriodCloseTransferAtBoundary(t, periodStart)) {
        continue;
      }
      paidByCategory[t.categoryId] =
          (paidByCategory[t.categoryId] ?? 0.0) + t.amount;
    }

    for (final liab in liabilities) {
      final liabId = liab.id;
      if (liabId == null) continue;
      final paid = paidByCategory[liab.budgetCategoryId] ?? 0.0;
      result[liabId] = paid > 0 ? paid : 0.0;
    }
    return result;
  }

  void _recomputeLiabilityPaymentsForActivePeriod() {
    _paidLiabilitiesThisMonth.clear();
    if (liabilities.isEmpty) return;

    final now = DateTime.now();
    final start = activePeriodStart ?? DateTime(now.year, now.month, 1);
    final endExclusive = _activePeriodEndExclusive();

    _paidLiabilitiesThisMonth.addAll(
      computePaidByLiabilityForPeriod(
        liabilities: liabilities,
        transactions: transactions,
        periodStart: start,
        periodEndExclusive: endExclusive,
      ),
    );
  }

  void _recomputeFundContributionsForActivePeriod() {
    _contributedToFundsThisMonth.clear();
    if (sinkingFunds.isEmpty) return;

    final now = DateTime.now();
    final start = activePeriodStart ?? DateTime(now.year, now.month, 1);
    final endExclusive = _activePeriodEndExclusive();

    final contributionByCategory = <int, double>{};
    for (final t in transactions) {
      // Match reports logic: count only positive savings transactions in active period.
      if (t.amount <= 0) continue;
      if (t.date.isBefore(start) || !t.date.isBefore(endExclusive)) continue;
      if (_isPreviousPeriodCloseTransferAtBoundary(t, start)) continue;
      contributionByCategory[t.categoryId] =
          (contributionByCategory[t.categoryId] ?? 0.0) + t.amount;
    }

    for (final fund in sinkingFunds) {
      final fundId = fund.id;
      final categoryId = fund.budgetCategoryId;
      if (fundId == null || categoryId == null) continue;
      _contributedToFundsThisMonth[fundId] =
          contributionByCategory[categoryId] ?? 0.0;
    }
  }

  // Example of adding a generic refresh method you can call after performing an action
  Future<void> refresh() async {
    await loadAllData();
  }
}
