import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart' as models;
import '../../providers/app_state.dart';
import '../../services/period_summary_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../compact_cards.dart';

enum TransactionDateFilterMode { all, day, range, month }

@immutable
class TransactionFilterState {
  final int? categoryId;
  final bool hideDebt;
  final TransactionDateFilterMode dateMode;
  final DateTime? singleDate;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? monthDate;
  final double? minAmount;
  final double? maxAmount;

  const TransactionFilterState({
    this.categoryId,
    this.hideDebt = false,
    this.dateMode = TransactionDateFilterMode.all,
    this.singleDate,
    this.startDate,
    this.endDate,
    this.monthDate,
    this.minAmount,
    this.maxAmount,
  });

  static const empty = TransactionFilterState();

  int get activeCount {
    var count = 0;
    if (categoryId != null) count++;
    if (hideDebt) count++;
    if (dateMode != TransactionDateFilterMode.all) count++;
    if (minAmount != null || maxAmount != null) count++;
    return count;
  }

  bool get hasFilters => activeCount > 0;

  DateTime? get _effectiveSingleDate =>
      dateMode == TransactionDateFilterMode.day ? singleDate : null;

  DateTime? get _effectiveStartDate {
    switch (dateMode) {
      case TransactionDateFilterMode.range:
        return startDate;
      case TransactionDateFilterMode.month:
        return monthDate != null
            ? DateTime(monthDate!.year, monthDate!.month, 1)
            : null;
      case TransactionDateFilterMode.all:
      case TransactionDateFilterMode.day:
        return null;
    }
  }

  DateTime? get _effectiveEndDate {
    switch (dateMode) {
      case TransactionDateFilterMode.range:
        return endDate;
      case TransactionDateFilterMode.month:
        return monthDate != null
            ? DateTime(monthDate!.year, monthDate!.month + 1, 0)
            : null;
      case TransactionDateFilterMode.all:
      case TransactionDateFilterMode.day:
        return null;
    }
  }

  /// Filters [transactions] via [PeriodSummaryService.filterTransactions]
  /// so range & month end-dates are always inclusive (fixes B6).
  List<models.Transaction> apply({
    required List<models.Transaction> transactions,
    required Set<int> debtCategoryIds,
  }) {
    return PeriodSummaryService.filterTransactions(
      transactions: transactions,
      debtCategoryIds: debtCategoryIds,
      categoryId: categoryId,
      hideDebt: hideDebt,
      singleDate: _effectiveSingleDate,
      startDate: _effectiveStartDate,
      endDate: _effectiveEndDate,
      minAmount: minAmount,
      maxAmount: maxAmount,
    );
  }

  TransactionFilterState copyWith({
    int? categoryId,
    bool clearCategoryId = false,
    bool? hideDebt,
    TransactionDateFilterMode? dateMode,
    DateTime? singleDate,
    DateTime? startDate,
    DateTime? endDate,
    DateTime? monthDate,
    bool clearDate = false,
    double? minAmount,
    double? maxAmount,
    bool clearAmount = false,
  }) {
    return TransactionFilterState(
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      hideDebt: hideDebt ?? this.hideDebt,
      dateMode: clearDate
          ? TransactionDateFilterMode.all
          : (dateMode ?? this.dateMode),
      singleDate: clearDate ? null : (singleDate ?? this.singleDate),
      startDate: clearDate ? null : (startDate ?? this.startDate),
      endDate: clearDate ? null : (endDate ?? this.endDate),
      monthDate: clearDate ? null : (monthDate ?? this.monthDate),
      minAmount: clearAmount ? null : (minAmount ?? this.minAmount),
      maxAmount: clearAmount ? null : (maxAmount ?? this.maxAmount),
    );
  }
}

/// Opens the keyboard-aware Transaction Filter modal bottom sheet.
/// Returns the updated [TransactionFilterState], or `null` if dismissed.
Future<TransactionFilterState?> showTransactionFilterSheet(
  BuildContext context, {
  required TransactionFilterState initialFilter,
}) {
  return showModalBottomSheet<TransactionFilterState>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TransactionFilterSheet(initialFilter: initialFilter),
  );
}

class _TransactionFilterSheet extends StatefulWidget {
  final TransactionFilterState initialFilter;

  const _TransactionFilterSheet({required this.initialFilter});

  @override
  State<_TransactionFilterSheet> createState() =>
      _TransactionFilterSheetState();
}

class _TransactionFilterSheetState extends State<_TransactionFilterSheet> {
  int? _categoryId;
  late bool _hideDebt;
  late TransactionDateFilterMode _dateMode;
  DateTime? _singleDate;
  DateTime? _startDate;
  DateTime? _endDate;
  DateTime? _monthDate;
  double? _minAmount;
  double? _maxAmount;

  late final double _minAvail;
  late final double _maxAvail;
  late RangeValues _sliderValues;
  late final TextEditingController _minCtrl;
  late final TextEditingController _maxCtrl;
  late final List<DateTime> _monthOptions;

  @override
  void initState() {
    super.initState();
    final f = widget.initialFilter;
    _categoryId = f.categoryId;
    _hideDebt = f.hideDebt;
    _dateMode = f.dateMode;
    _singleDate = f.singleDate;
    _startDate = f.startDate;
    _endDate = f.endDate;
    _monthDate = f.monthDate;
    _minAmount = f.minAmount;
    _maxAmount = f.maxAmount;

    final now = DateTime.now();
    _monthOptions = List.generate(24, (i) {
      final base = DateTime(now.year, now.month - i, 1);
      return DateTime(base.year, base.month, 1);
    });

    final appState = Provider.of<AppState>(context, listen: false);
    double minA = 0.0;
    double maxA = 1000.0;
    if (appState.transactions.isNotEmpty) {
      double lo = double.infinity;
      double hi = 0.0;
      for (final t in appState.transactions) {
        final abs = t.amount.abs();
        if (abs < lo) lo = abs;
        if (abs > hi) hi = abs;
      }
      minA = lo.isFinite ? lo.floorToDouble() : 0.0;
      maxA = hi > minA ? hi.ceilToDouble() : minA + 10.0;
    }
    _minAvail = minA;
    _maxAvail = maxA;

    final startVal = (_minAmount ?? _minAvail).clamp(_minAvail, _maxAvail);
    final endVal = (_maxAmount ?? _maxAvail).clamp(startVal, _maxAvail);
    _sliderValues = RangeValues(startVal, endVal);

    _minCtrl = TextEditingController(
      text: _minAmount != null ? _minAmount!.toStringAsFixed(0) : '',
    );
    _maxCtrl = TextEditingController(
      text: _maxAmount != null ? _maxAmount!.toStringAsFixed(0) : '',
    );
  }

  @override
  void dispose() {
    _minCtrl.dispose();
    _maxCtrl.dispose();
    super.dispose();
  }

  void _onDateModeChanged(TransactionDateFilterMode mode) {
    final now = DateTime.now();
    setState(() {
      _dateMode = mode;
      switch (mode) {
        case TransactionDateFilterMode.all:
          _singleDate = null;
          _startDate = null;
          _endDate = null;
          _monthDate = null;
          break;
        case TransactionDateFilterMode.day:
          _singleDate = _singleDate ?? AppFormatters.dateOnly(now);
          _startDate = null;
          _endDate = null;
          _monthDate = null;
          break;
        case TransactionDateFilterMode.range:
          _startDate = _startDate ?? DateTime(now.year, now.month, 1);
          _endDate = _endDate ?? AppFormatters.dateOnly(now);
          _singleDate = null;
          _monthDate = null;
          break;
        case TransactionDateFilterMode.month:
          _monthDate = _monthDate ?? _monthOptions.first;
          _singleDate = null;
          _startDate = null;
          _endDate = null;
          break;
      }
    });
  }

  void _clearAll() {
    setState(() {
      _categoryId = null;
      _hideDebt = false;
      _dateMode = TransactionDateFilterMode.all;
      _singleDate = null;
      _startDate = null;
      _endDate = null;
      _monthDate = null;
      _minAmount = null;
      _maxAmount = null;
      _sliderValues = RangeValues(_minAvail, _maxAvail);
      _minCtrl.clear();
      _maxCtrl.clear();
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      TransactionFilterState(
        categoryId: _categoryId,
        hideDebt: _hideDebt,
        dateMode: _dateMode,
        singleDate: _dateMode == TransactionDateFilterMode.day
            ? _singleDate
            : null,
        startDate: _dateMode == TransactionDateFilterMode.range
            ? _startDate
            : null,
        endDate: _dateMode == TransactionDateFilterMode.range ? _endDate : null,
        monthDate: _dateMode == TransactionDateFilterMode.month
            ? _monthDate
            : null,
        minAmount: _minAmount,
        maxAmount: _maxAmount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appState = Provider.of<AppState>(context);
    final currencyCode = appState.currencyCode;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final validCategories = appState.categories
        .where((c) => c.id != null)
        .toList();
    final validCategoryId =
        (_categoryId != null && validCategories.any((c) => c.id == _categoryId))
        ? _categoryId
        : null;

    final validMonth =
        (_monthDate != null &&
            _monthOptions.any(
              (m) => m.year == _monthDate!.year && m.month == _monthDate!.month,
            ))
        ? DateTime(_monthDate!.year, _monthDate!.month, 1)
        : _monthOptions.first;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Filter Transactions',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(onPressed: _clearAll, child: const Text('Reset')),
              ],
            ),
            const SizedBox(height: 10),

            // Category dropdown bound by int? ID (fixes B8)
            DropdownButtonFormField<int?>(
              key: ValueKey<int?>(validCategoryId),
              initialValue: validCategoryId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('All Categories'),
                ),
                ...validCategories.map(
                  (c) => DropdownMenuItem<int?>(
                    value: c.id,
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 10),

            // Hide debt toggle
            GroupedSurface(
              showDividers: false,
              children: [
                SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 0,
                  ),
                  title: Text(
                    'Hide debt payments',
                    style: theme.textTheme.titleSmall,
                  ),
                  value: _hideDebt,
                  onChanged: (v) => setState(() => _hideDebt = v),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Date mode segmented bar
            Text('Date', style: compactSectionTitleStyle(context)),
            const SizedBox(height: 6),
            CompactSegmentedBar<TransactionDateFilterMode>(
              selected: _dateMode,
              onChanged: _onDateModeChanged,
              segments: const [
                CompactSegment(
                  value: TransactionDateFilterMode.all,
                  label: 'All',
                ),
                CompactSegment(
                  value: TransactionDateFilterMode.day,
                  label: 'Day',
                ),
                CompactSegment(
                  value: TransactionDateFilterMode.range,
                  label: 'Range',
                ),
                CompactSegment(
                  value: TransactionDateFilterMode.month,
                  label: 'Month',
                ),
              ],
            ),

            if (_dateMode == TransactionDateFilterMode.day) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                label: Text(
                  _singleDate == null
                      ? 'Pick a day'
                      : AppFormatters.formatShortDate(_singleDate!),
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _singleDate ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => _singleDate = picked);
                  }
                },
              ),
            ],

            if (_dateMode == TransactionDateFilterMode.range) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.date_range_rounded, size: 16),
                label: Text(
                  '${AppFormatters.formatShortDate(_startDate ?? DateTime.now())} – ${AppFormatters.formatShortDate(_endDate ?? DateTime.now())}',
                ),
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                    initialDateRange: DateTimeRange(
                      start: _startDate ?? DateTime(now.year, now.month, 1),
                      end: _endDate ?? now,
                    ),
                    initialEntryMode: DatePickerEntryMode.calendarOnly,
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _startDate = picked.start;
                      _endDate = picked.end;
                    });
                  }
                },
              ),
            ],

            if (_dateMode == TransactionDateFilterMode.month) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<DateTime>(
                key: ValueKey<DateTime>(validMonth),
                initialValue: validMonth,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Month'),
                items: _monthOptions
                    .map(
                      (m) => DropdownMenuItem<DateTime>(
                        value: m,
                        child: Text(
                          '${AppFormatters.monthName(m.month)} ${m.year}',
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (dt) {
                  if (dt != null) setState(() => _monthDate = dt);
                },
              ),
            ],

            // Amount Range
            const SizedBox(height: 14),
            Row(
              children: [
                Text('Amount Range', style: compactSectionTitleStyle(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${AppFormatters.formatAmount(_sliderValues.start, currencyCode: currencyCode, decimals: 0)} – ${AppFormatters.formatAmount(_sliderValues.end, currencyCode: currencyCode, decimals: 0)}',
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tabularAmountStyle(compactMutedStyle(context)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minCtrl,
                    decoration: InputDecoration(
                      labelText: 'Min',
                      prefixText: AppFormatters.inputPrefix(currencyCode),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (val) {
                      final parsed = double.tryParse(val.trim());
                      setState(() {
                        if (parsed == null) {
                          _minAmount = null;
                          _sliderValues = RangeValues(
                            _minAvail,
                            _sliderValues.end,
                          );
                        } else {
                          _minAmount = parsed;
                          final clamped = parsed.clamp(_minAvail, _maxAvail);
                          _sliderValues = RangeValues(
                            clamped,
                            _sliderValues.end < clamped
                                ? clamped
                                : _sliderValues.end,
                          );
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _maxCtrl,
                    decoration: InputDecoration(
                      labelText: 'Max',
                      prefixText: AppFormatters.inputPrefix(currencyCode),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (val) {
                      final parsed = double.tryParse(val.trim());
                      setState(() {
                        if (parsed == null) {
                          _maxAmount = null;
                          _sliderValues = RangeValues(
                            _sliderValues.start,
                            _maxAvail,
                          );
                        } else {
                          _maxAmount = parsed;
                          final clamped = parsed.clamp(_minAvail, _maxAvail);
                          _sliderValues = RangeValues(
                            _sliderValues.start > clamped
                                ? clamped
                                : _sliderValues.start,
                            clamped,
                          );
                        }
                      });
                    },
                  ),
                ),
              ],
            ),
            RangeSlider(
              values: _sliderValues,
              min: _minAvail,
              max: _maxAvail,
              labels: RangeLabels(
                AppFormatters.formatAmount(
                  _sliderValues.start,
                  currencyCode: currencyCode,
                  decimals: 0,
                ),
                AppFormatters.formatAmount(
                  _sliderValues.end,
                  currencyCode: currencyCode,
                  decimals: 0,
                ),
              ),
              onChanged: (values) {
                setState(() {
                  _sliderValues = values;
                  final atFullBounds =
                      (values.start - _minAvail).abs() < 0.5 &&
                      (values.end - _maxAvail).abs() < 0.5;
                  if (atFullBounds) {
                    _minAmount = null;
                    _maxAmount = null;
                    _minCtrl.clear();
                    _maxCtrl.clear();
                  } else {
                    _minAmount = values.start.roundToDouble();
                    _maxAmount = values.end.roundToDouble();
                    _minCtrl.text = _minAmount!.toStringAsFixed(0);
                    _maxCtrl.text = _maxAmount!.toStringAsFixed(0);
                  }
                });
              },
            ),
            const SizedBox(height: 10),

            // Footer CTAs
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _clearAll,
                    child: const Text('Clear'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 44,
                    child: FilledButton(
                      onPressed: _apply,
                      child: const Text('Apply Filters'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
