import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import '../db/rminder_database.dart';
import '../models/models.dart' as models;
import '../services/alerts_service.dart';
import '../services/period_summary_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/logger.dart';

/// Global app state managed via Provider.
class AppState extends ChangeNotifier {
  static const String _currencyCodeKey = 'currency_code';
  static const String _themePresetKey = 'theme_preset';
  static const String _themeModeKey = 'theme_mode';
  static const String _lastExpenseCatKey = 'last_expense_category_id';

  bool _disposed = false;
  bool _isLoading = false;
  bool get isLoading => _isLoading;
  Future<void>? _inFlightLoad;

  int _dataVersion = 0;
  int get dataVersion => _dataVersion;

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

  // Persisted settings state
  String _currencyCode = AppFormatters.defaultCurrencyCode;
  String get currencyCode => _currencyCode;

  AppThemePreset _themePreset = AppThemePreset.calmSlateMint;
  AppThemePreset get themePreset => _themePreset;

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  int? _lastUsedExpenseCategoryId;
  int? get lastUsedExpenseCategoryId => _lastUsedExpenseCategoryId;

  // O(1) lookup caches rebuilt after every load
  Map<int, models.BudgetCategory> _categoryById = const {};
  Map<int, models.BudgetCategory> get categoryById => _categoryById;

  List<models.Liability> _activeLiabilities = const [];
  List<models.Liability> get activeLiabilities => _activeLiabilities;

  List<models.Liability> _archivedLiabilities = const [];
  List<models.Liability> get archivedLiabilities => _archivedLiabilities;

  Set<int> _debtCategoryIds = const {};
  Set<int> get debtCategoryIds => _debtCategoryIds;

  Set<int> _activeDebtCategoryIds = const {};
  Set<int> get activeDebtCategoryIds => _activeDebtCategoryIds;

  Set<int> _fundCategoryIds = const {};
  Set<int> get fundCategoryIds => _fundCategoryIds;

  double _activeCarryIncome = 0.0;
  double get activeCarryIncome => _activeCarryIncome;

  List<int> _recentExpenseCategoryIds = const [];
  List<int> get recentExpenseCategoryIds => _recentExpenseCategoryIds;

  // Bulk closed-period history caches
  List<DateTime> _closedMonths = const [];
  List<DateTime> get closedMonths => _closedMonths;

  Map<DateTime, DateTime> _closedAtByStart = const {};
  Map<DateTime, DateTime> get closedAtByStart => _closedAtByStart;

  Map<DateTime, Map<int, models.BudgetSnapshot>> _budgetSnapshotsByPeriod =
      const {};
  Map<DateTime, Map<int, models.BudgetSnapshot>> get budgetSnapshotsByPeriod =>
      _budgetSnapshotsByPeriod;

  Map<DateTime, double> _incomeSumsByPeriod = const {};
  Map<DateTime, double> get incomeSumsByPeriod => _incomeSumsByPeriod;

  Map<DateTime, Map<int, double>> _spendingSnapshotsByPeriod = const {};
  Map<DateTime, Map<int, double>> get spendingSnapshotsByPeriod =>
      _spendingSnapshotsByPeriod;

  Map<DateTime, List<models.LiabilitySnapshot>> _liabilitySnapshotsByPeriod =
      const {};
  Map<DateTime, List<models.LiabilitySnapshot>> get liabilitySnapshotsByPeriod =>
      _liabilitySnapshotsByPeriod;

  Map<DateTime, List<models.FundSnapshot>> _fundSnapshotsByPeriod = const {};
  Map<DateTime, List<models.FundSnapshot>> get fundSnapshotsByPeriod =>
      _fundSnapshotsByPeriod;

  // Cached period summaries
  PeriodSummary? _cachedActivePeriodSummary;
  final Map<DateTime, PeriodSummary> _closedSummaryCache = {};

  AppState() {
    loadAllData();
  }

  void _notifySafe() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static ThemeMode themeModeFromStorage(String? value) {
    switch (value?.trim().toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  static String themeModeToStorage(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }

  Future<void> setCurrencyCode(String code) async {
    final normalized = AppFormatters.currencyForCode(code).code;
    if (_currencyCode == normalized) return;
    _currencyCode = normalized;
    _cachedActivePeriodSummary = null;
    _closedSummaryCache.clear();
    _notifySafe();
    try {
      await RMinderDatabase.instance.setSetting(_currencyCodeKey, normalized);
    } catch (e, st) {
      logError(e, st);
    }
  }

  Future<void> setThemePreset(AppThemePreset preset) async {
    if (_themePreset == preset) return;
    _themePreset = preset;
    _notifySafe();
    try {
      await RMinderDatabase.instance.setSetting(
        _themePresetKey,
        AppTheme.presetToStorage(preset),
      );
    } catch (e, st) {
      logError(e, st);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    _notifySafe();
    try {
      await RMinderDatabase.instance.setSetting(
        _themeModeKey,
        themeModeToStorage(mode),
      );
    } catch (e, st) {
      logError(e, st);
    }
  }

  Future<void> setLastUsedExpenseCategoryId(int categoryId) async {
    if (_lastUsedExpenseCategoryId == categoryId) return;
    _lastUsedExpenseCategoryId = categoryId;
    _notifySafe();
    try {
      await RMinderDatabase.instance.setSetting(
        _lastExpenseCatKey,
        categoryId.toString(),
      );
    } catch (e, st) {
      logError(e, st);
    }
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
    _notifySafe();

    try {
      final db = RMinderDatabase.instance;

      // First load active period and apply any pending category carryovers.
      await _loadActivePeriod();
      if (activePeriodStart != null) {
        await db.applyPendingCategoryCarryoversForPeriod(activePeriodStart!);
      }

      // Parallel fetch of core tables, settings, and bulk historical snapshots.
      final results = await Future.wait<dynamic>([
        db.getCategories(),
        db.getTransactions(),
        db.getAllLiabilities(),
        db.getSinkingFunds(),
        db.getIncomeSources(),
        db.getAllSettings(),
        db.getClosedMonthsWithClosedAt(),
        db.getAllBudgetSnapshotsGrouped(),
        db.getAllIncomeSnapshotSumsGrouped(),
        db.getAllSpendingSnapshotsGrouped(),
        db.getAllLiabilitySnapshotsGrouped(),
        db.getAllFundSnapshotsGrouped(),
      ]);

      categories = results[0] as List<models.BudgetCategory>;
      transactions = results[1] as List<models.Transaction>;
      liabilities = results[2] as List<models.Liability>;
      sinkingFunds = results[3] as List<models.SinkingFund>;
      incomeSources = results[4] as List<models.IncomeSource>;

      final settings = results[5] as Map<String, String>;
      _applySettingsMap(settings);

      final closedEntries = results[6] as List<Map<String, DateTime>>;
      _closedMonths = closedEntries.map((e) => e['start']!).toList()
        ..sort((a, b) => a.compareTo(b));
      _closedAtByStart = {
        for (final e in closedEntries) e['start']!: e['closedAt']!,
      };

      _budgetSnapshotsByPeriod =
          results[7] as Map<DateTime, Map<int, models.BudgetSnapshot>>;
      _incomeSumsByPeriod = results[8] as Map<DateTime, double>;
      _spendingSnapshotsByPeriod =
          results[9] as Map<DateTime, Map<int, double>>;
      _liabilitySnapshotsByPeriod =
          results[10] as Map<DateTime, List<models.LiabilitySnapshot>>;
      _fundSnapshotsByPeriod =
          results[11] as Map<DateTime, List<models.FundSnapshot>>;

      _recomputeLiabilityPaymentsForActivePeriod();
      _recomputeFundContributionsForActivePeriod();
      _rebuildDerivedCaches();
      _dataVersion++;
    } catch (e, st) {
      logError(e, st);
    } finally {
      _isLoading = false;
      _notifySafe();
    }
  }

  void _applySettingsMap(Map<String, String> settings) {
    _currencyCode = AppFormatters.currencyForCode(
      settings[_currencyCodeKey],
    ).code;
    _themePreset = AppTheme.presetFromStorage(settings[_themePresetKey]);
    _themeMode = themeModeFromStorage(settings[_themeModeKey]);
    _lastUsedExpenseCategoryId = int.tryParse(
      settings[_lastExpenseCatKey] ?? '',
    );

    if (activePeriodStart != null) {
      final carryKey = AppFormatters.carryIncomeKey(activePeriodStart!);
      final rawCarry = settings[carryKey];
      _activeCarryIncome = double.tryParse(rawCarry ?? '') ?? 0.0;
    } else {
      _activeCarryIncome = 0.0;
    }
  }

  void _rebuildDerivedCaches() {
    _categoryById = {
      for (final c in categories)
        if (c.id != null) c.id!: c,
    };

    _activeLiabilities = liabilities.where((l) => !l.isArchived).toList();
    _archivedLiabilities = liabilities.where((l) => l.isArchived).toList();

    _debtCategoryIds = liabilities.map((l) => l.budgetCategoryId).toSet();
    _activeDebtCategoryIds = _activeLiabilities
        .map((l) => l.budgetCategoryId)
        .toSet();
    _fundCategoryIds = sinkingFunds
        .where((f) => f.budgetCategoryId != null)
        .map((f) => f.budgetCategoryId!)
        .toSet();

    // Top 5 most recently used non-debt/non-fund active expense category IDs.
    final sortedTxns = List<models.Transaction>.from(transactions)
      ..sort((a, b) => b.date.compareTo(a.date));
    final recentIds = <int>[];
    final seen = <int>{};

    bool isValidExpenseCat(int catId) {
      if (_debtCategoryIds.contains(catId) || _fundCategoryIds.contains(catId)) {
        return false;
      }
      final cat = _categoryById[catId];
      return cat != null && cat.inBudget;
    }

    if (_lastUsedExpenseCategoryId != null &&
        isValidExpenseCat(_lastUsedExpenseCategoryId!)) {
      seen.add(_lastUsedExpenseCategoryId!);
      recentIds.add(_lastUsedExpenseCategoryId!);
    }

    for (final t in sortedTxns) {
      if (recentIds.length >= 5) break;
      if (t.amount <= 0) continue;
      if (seen.contains(t.categoryId)) continue;
      if (!isValidExpenseCat(t.categoryId)) continue;
      seen.add(t.categoryId);
      recentIds.add(t.categoryId);
    }

    if (recentIds.length < 5) {
      for (final c in categories) {
        if (recentIds.length >= 5) break;
        final id = c.id;
        if (id == null || seen.contains(id)) continue;
        if (!isValidExpenseCat(id)) continue;
        seen.add(id);
        recentIds.add(id);
      }
    }
    _recentExpenseCategoryIds = recentIds;

    _closedSummaryCache.clear();
    _cachedActivePeriodSummary = _computeActivePeriodSummary();
  }

  Future<void> _loadActivePeriod() async {
    activePeriodStart = await RMinderDatabase.instance.getActivePeriodStart();
  }

  DateTime _activePeriodStartOrDefault() {
    final now = DateTime.now();
    return activePeriodStart ?? DateTime(now.year, now.month, 1);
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

    final start = _activePeriodStartOrDefault();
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

    final start = _activePeriodStartOrDefault();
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

  /// Newest-first list of selectable periods: active period followed by closed periods.
  List<DateTime> get allowedPeriods {
    final activeDate = AppFormatters.dateOnly(_activePeriodStartOrDefault());
    final set = <DateTime>{activeDate, ..._closedMonths.map(AppFormatters.dateOnly)};
    final list = set.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }

  bool isPeriodClosed(DateTime periodStart) {
    final key = AppFormatters.dateOnly(periodStart);
    return _closedAtByStart.containsKey(key);
  }

  double? _previousPeriodExpenseSpending(DateTime targetPeriodStart) {
    final targetDate = AppFormatters.dateOnly(targetPeriodStart);
    final closedSorted = _closedMonths.map(AppFormatters.dateOnly).toList()
      ..sort((a, b) => a.compareTo(b));

    DateTime? prevKey;
    for (final closedDate in closedSorted) {
      if (closedDate.isBefore(targetDate)) {
        prevKey = closedDate;
      }
    }
    if (prevKey == null) return null;

    final prevSpending = _spendingSnapshotsByPeriod[prevKey];
    if (prevSpending == null) return null;

    final prevDebtCatIds = (_liabilitySnapshotsByPeriod[prevKey] ?? const [])
        .map((l) => l.categoryId)
        .toSet();
    final prevFundCatIds = (_fundSnapshotsByPeriod[prevKey] ?? const [])
        .where((f) => f.categoryId != null)
        .map((f) => f.categoryId!)
        .toSet();

    double total = 0.0;
    for (final entry in prevSpending.entries) {
      if (prevDebtCatIds.contains(entry.key) ||
          prevFundCatIds.contains(entry.key)) {
        continue;
      }
      total += entry.value;
    }
    return total;
  }

  PeriodSummary _computeActivePeriodSummary() {
    final start = _activePeriodStartOrDefault();
    final today = AppFormatters.dateOnly(DateTime.now());
    final startDate = AppFormatters.dateOnly(start);
    final endInclusive = today.isBefore(startDate) ? startDate : today;

    return PeriodSummaryService.buildActiveSummary(
      periodStart: start,
      periodEndInclusive: endInclusive,
      categories: categories,
      transactions: transactions,
      liabilities: liabilities,
      sinkingFunds: sinkingFunds,
      incomeSources: incomeSources,
      paidByLiabilityId: _paidLiabilitiesThisMonth,
      contributedByFundId: _contributedToFundsThisMonth,
      carryIncome: _activeCarryIncome,
      previousPeriodSpending: _previousPeriodExpenseSpending(start),
      currencyCode: _currencyCode,
    );
  }

  /// Cached summary for the active period (zero recomputation inside build()).
  PeriodSummary get activePeriodSummary {
    return _cachedActivePeriodSummary ??= _computeActivePeriodSummary();
  }

  /// Summary for either the active period or a historical closed period.
  PeriodSummary summaryForPeriod(DateTime periodStart) {
    final key = AppFormatters.dateOnly(periodStart);
    if (!isPeriodClosed(key)) {
      return activePeriodSummary;
    }

    final cached = _closedSummaryCache[key];
    if (cached != null) return cached;

    final closedAt = _closedAtByStart[key];
    final endInclusive = closedAt != null
        ? AppFormatters.dateOnly(closedAt)
        : key;

    final fallbackNames = <int, String>{
      for (final entry in _categoryById.entries) entry.key: entry.value.name,
    };

    final summary = PeriodSummaryService.buildClosedSummary(
      periodStart: key,
      periodEndInclusive: endInclusive,
      income: _incomeSumsByPeriod[key] ?? 0.0,
      budgetSnapshots: _budgetSnapshotsByPeriod[key] ?? const {},
      spendingSnapshots: _spendingSnapshotsByPeriod[key] ?? const {},
      liabilitySnapshots: _liabilitySnapshotsByPeriod[key] ?? const [],
      fundSnapshots: _fundSnapshotsByPeriod[key] ?? const [],
      fallbackCategoryNames: fallbackNames,
      previousPeriodSpending: _previousPeriodExpenseSpending(key),
      currencyCode: _currencyCode,
    );
    _closedSummaryCache[key] = summary;
    return summary;
  }

  /// Chronological trend history up to [selectedStart] (capped to [maxPeriods]).
  List<PeriodTrendPoint> periodTrendHistory({
    required DateTime selectedStart,
    int maxPeriods = 10,
  }) {
    final selectedKey = AppFormatters.dateOnly(selectedStart);
    final ascending = allowedPeriods.reversed.toList();
    final eligible = ascending
        .where((p) => !p.isAfter(selectedKey))
        .toList();
    final startIdx = eligible.length > maxPeriods
        ? eligible.length - maxPeriods
        : 0;
    final window = eligible.sublist(startIdx);

    return window.map((p) {
      final summary = summaryForPeriod(p);
      return PeriodTrendPoint(
        periodStart: p,
        spending: summary.expenseMetrics.spent,
        debtPaid: summary.totalDebtPaid,
        savingsContributed: summary.totalSavingsContributed,
      );
    }).toList();
  }

  /// Inserts a transaction, optionally remembers the last-used expense category,
  /// refreshes state, and returns the inserted transaction ID (for Undo support).
  Future<int> addTransaction(
    models.Transaction txn, {
    bool rememberExpenseCategory = true,
  }) async {
    final insertedId = await RMinderDatabase.instance.insertTransaction(txn);
    if (rememberExpenseCategory &&
        !_debtCategoryIds.contains(txn.categoryId) &&
        !_fundCategoryIds.contains(txn.categoryId)) {
      _lastUsedExpenseCategoryId = txn.categoryId;
      try {
        await RMinderDatabase.instance.setSetting(
          _lastExpenseCatKey,
          txn.categoryId.toString(),
        );
      } catch (_) {}
    }
    await refresh();
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        await AlertsService.scheduleDailyRecordReminder();
      } catch (_) {}
    }
    return insertedId;
  }

  /// Deletes a transaction by ID and refreshes state (used by Undo SnackBar).
  Future<void> deleteTransactionById(int id) async {
    await RMinderDatabase.instance.deleteTransaction(id);
    await refresh();
  }

  /// Syncs active categories to the Android Home Screen Quick-Add Widget (fixes B10).
  Future<void> syncWidgetCategories() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final cats = await RMinderDatabase.instance.getCategories();
      final mapped = cats.map((c) => {'id': c.id, 'name': c.name}).toList();
      await HomeWidget.saveWidgetData<String>(
        'categories_json',
        json.encode(mapped),
      );
      await HomeWidget.saveWidgetData<int>('cat_list_visible', 0);
      final idx = await HomeWidget.getWidgetData<int>('cat_index');
      if (idx == null) {
        await HomeWidget.saveWidgetData<int>('cat_index', 0);
      }
      await HomeWidget.updateWidget(name: 'QuickAddWidgetProvider');
    } catch (_) {}
  }

  /// Reloads all state from SQLite.
  Future<void> refresh() async {
    await loadAllData();
  }
}
