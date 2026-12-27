import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../db/rminder_database.dart';
import '../../models/models.dart' as models;
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import '../../utils/currency_input_formatter.dart';
import '../../utils/formatters.dart';
import '../../utils/logger.dart';
import '../../utils/mutation_guard.dart';
import '../compact_cards.dart';

/// Opens the unified Quick-Log / Edit Transaction modal bottom sheet.
/// Returns `true` if a transaction was saved or deleted, `false` if cancelled.
Future<bool> showTransactionFormSheet(
  BuildContext context, {
  models.Transaction? existing,
  int? initialCategoryId,
  double? initialAmount,
  String? initialNote,
  DateTime? initialDate,
}) async {
  final appState = Provider.of<AppState>(context, listen: false);
  if (appState.categories.isEmpty) {
    await appState.loadAllData();
  }
  if (!context.mounted) return false;

  final outcome = await showModalBottomSheet<_TxnSheetOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TransactionFormSheet(
      existing: existing,
      initialCategoryId: initialCategoryId,
      initialAmount: initialAmount,
      initialNote: initialNote,
      initialDate: initialDate,
    ),
  );

  if (outcome == null) return false;
  if (context.mounted) {
    showUndoSnackBar(
      context,
      message: outcome.message,
      onUndo: outcome.onUndo,
    );
  }
  return true;
}

class _TxnSheetOutcome {
  final String message;
  final VoidCallback? onUndo;

  const _TxnSheetOutcome({required this.message, this.onUndo});
}

class _TransactionFormSheet extends StatefulWidget {
  final models.Transaction? existing;
  final int? initialCategoryId;
  final double? initialAmount;
  final String? initialNote;
  final DateTime? initialDate;

  const _TransactionFormSheet({
    this.existing,
    this.initialCategoryId,
    this.initialAmount,
    this.initialNote,
    this.initialDate,
  });

  @override
  State<_TransactionFormSheet> createState() => _TransactionFormSheetState();
}

class _TransactionFormSheetState extends State<_TransactionFormSheet> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late final FocusNode _amountFocus;

  int? _selectedCategoryId;
  late DateTime _selectedDate;
  bool _isWithdrawal = false;
  bool _submitting = false;
  String? _errorText;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final startAmt = existing != null
        ? existing.amount.abs()
        : (widget.initialAmount != null && widget.initialAmount! > 0
              ? widget.initialAmount!.abs()
              : 0.0);

    _amountCtrl = TextEditingController(text: startAmt.toStringAsFixed(2));
    _noteCtrl = TextEditingController(
      text: existing?.note ?? widget.initialNote ?? '',
    );
    _amountFocus = FocusNode();
    _selectedDate = existing?.date ?? widget.initialDate ?? DateTime.now();
    _isWithdrawal = existing != null && existing.amount < 0;

    final appState = Provider.of<AppState>(context, listen: false);
    _selectedCategoryId = _resolveInitialCategoryId(appState);

    _amountCtrl.addListener(_onAmountChanged);
  }

  void _onAmountChanged() {
    if (mounted) {
      setState(() {
        if (_errorText != null) _errorText = null;
      });
    }
  }

  int? _resolveInitialCategoryId(AppState state) {
    if (state.categories.isEmpty) return null;

    bool exists(int? id) => id != null && state.categoryById.containsKey(id);

    // 1. Existing transaction's category when editing
    if (widget.existing != null && exists(widget.existing!.categoryId)) {
      return widget.existing!.categoryId;
    }

    // 2. Explicit caller-provided initialCategoryId
    if (exists(widget.initialCategoryId)) {
      return widget.initialCategoryId;
    }

    bool isActiveExpense(int id) {
      final cat = state.categoryById[id];
      return cat != null &&
          cat.inBudget &&
          !state.debtCategoryIds.contains(id) &&
          !state.fundCategoryIds.contains(id);
    }

    // 3. Last-used expense category
    if (state.lastUsedExpenseCategoryId != null &&
        isActiveExpense(state.lastUsedExpenseCategoryId!)) {
      return state.lastUsedExpenseCategoryId;
    }

    // 4. First active non-debt/non-fund expense category
    for (final cat in state.categories) {
      final id = cat.id;
      if (id != null && isActiveExpense(id)) {
        return id;
      }
    }

    // 5. Fallback to first category
    return state.categories.first.id;
  }

  @override
  void dispose() {
    _amountCtrl.removeListener(_onAmountChanged);
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  double get _parsedAbsAmount {
    final cleaned = _amountCtrl.text.trim().replaceAll(',', '');
    return double.tryParse(cleaned) ?? 0.0;
  }

  bool _isDateInActivePeriod(AppState state, DateTime date) {
    final start = state.activePeriodStart;
    if (start == null) return true;
    final startDate = AppFormatters.dateOnly(start);
    final today = AppFormatters.dateOnly(DateTime.now());
    final d = AppFormatters.dateOnly(date);
    return !d.isBefore(startDate) && !d.isAfter(today);
  }

  ({String text, Color color})? _buildLivePreview(
    BuildContext context,
    AppState state,
    int? categoryId,
  ) {
    if (categoryId == null) return null;
    final fin = context.financeColors;
    final theme = Theme.of(context);
    final currencyCode = state.currencyCode;
    final amt = _parsedAbsAmount;
    final signedAmt = _isWithdrawal ? -amt : amt;

    // 1. Sinking fund preview
    if (state.fundCategoryIds.contains(categoryId)) {
      models.SinkingFund? fund;
      for (final f in state.sinkingFunds) {
        if (f.budgetCategoryId == categoryId) {
          fund = f;
          break;
        }
      }
      if (fund == null) return null;
      double projectedBalance = fund.balance + signedAmt;
      if (_isEditing && widget.existing!.categoryId == categoryId) {
        projectedBalance -= widget.existing!.amount;
      }
      projectedBalance = projectedBalance.clamp(0.0, double.infinity);
      final balStr = AppFormatters.formatAmount(
        projectedBalance,
        currencyCode: currencyCode,
      );
      return (
        text: '${fund.name}: $balStr balance after this',
        color: _isWithdrawal ? fin.warning : fin.savings,
      );
    }

    // 2. Debt / liability preview
    if (state.debtCategoryIds.contains(categoryId)) {
      models.Liability? liab;
      for (final l in state.liabilities) {
        if (l.budgetCategoryId == categoryId) {
          liab = l;
          break;
        }
      }
      if (liab == null) return null;
      double projectedBalance = liab.balance - signedAmt;
      if (_isEditing && widget.existing!.categoryId == categoryId) {
        projectedBalance += widget.existing!.amount;
      }
      projectedBalance = projectedBalance.clamp(0.0, double.infinity);
      final balStr = AppFormatters.formatAmount(
        projectedBalance,
        currencyCode: currencyCode,
      );
      return (
        text: '${liab.name}: $balStr left to pay off',
        color: fin.debt,
      );
    }

    // 3. Regular expense category live remaining-budget preview
    final summary = state.activePeriodSummary;
    for (final exp in summary.expenses) {
      if (exp.categoryId != categoryId) continue;
      if (exp.limit <= 0.005) {
        final cat = state.categoryById[categoryId];
        return (
          text: '${cat?.name ?? exp.name}: No monthly limit set',
          color: theme.colorScheme.onSurfaceVariant,
        );
      }
      double projectedSpent = exp.spent;
      if (_isEditing &&
          widget.existing!.categoryId == categoryId &&
          _isDateInActivePeriod(state, widget.existing!.date)) {
        projectedSpent -= widget.existing!.amount;
      }
      if (_isDateInActivePeriod(state, _selectedDate)) {
        projectedSpent += signedAmt;
      }
      final remaining = exp.limit - projectedSpent;
      if (remaining >= -0.005) {
        final leftStr = AppFormatters.formatAmount(
          remaining.abs(),
          currencyCode: currencyCode,
        );
        final nearLimit = remaining <= exp.limit * 0.15;
        return (
          text: '${exp.name}: $leftStr left after this',
          color: nearLimit ? fin.warning : fin.positive,
        );
      } else {
        final overStr = AppFormatters.formatAmount(
          remaining.abs(),
          currencyCode: currencyCode,
        );
        return (
          text: '${exp.name}: $overStr over plan after this',
          color: fin.negative,
        );
      }
    }

    final cat = state.categoryById[categoryId];
    if (cat != null && cat.budgetLimit > 0.005) {
      final remaining = cat.budgetLimit - signedAmt;
      if (remaining >= -0.005) {
        return (
          text:
              '${cat.name}: ${AppFormatters.formatAmount(remaining.abs(), currencyCode: currencyCode)} left after this',
          color: fin.positive,
        );
      }
      return (
        text:
            '${cat.name}: ${AppFormatters.formatAmount(remaining.abs(), currencyCode: currencyCode)} over plan after this',
        color: fin.negative,
      );
    }

    return null;
  }

  Future<void> _pickCustomDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _selectedDate.hour,
          _selectedDate.minute,
        );
      });
    }
  }

  Future<void> _save(AppState appState) async {
    if (_submitting) return;
    final catId = _selectedCategoryId;
    final absAmount = _parsedAbsAmount;

    if (catId == null || !appState.categoryById.containsKey(catId)) {
      setState(() => _errorText = 'Please select a category.');
      return;
    }
    if (absAmount <= 0) {
      setState(() => _errorText = 'Amount must be greater than 0.');
      return;
    }
    if (_errorText != null) {
      setState(() => _errorText = null);
    }

    final signedAmount = _isWithdrawal ? -absAmount : absAmount;
    final note = _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
    final isExpenseCat =
        !appState.debtCategoryIds.contains(catId) &&
        !appState.fundCategoryIds.contains(catId);
    final currencyCode = appState.currencyCode;
    final catName = appState.categoryById[catId]?.name ?? 'Category';

    setState(() => _submitting = true);
    try {
      if (_isEditing) {
        final previous = widget.existing!;
        final updated = models.Transaction(
          id: previous.id,
          categoryId: catId,
          amount: signedAmount,
          date: _selectedDate,
          note: note,
        );
        await runGuardedMutation(
          context: context,
          failureMessage: 'Failed to update transaction.',
          action: () async {
            await RMinderDatabase.instance.updateTransaction(updated);
            if (isExpenseCat) {
              await appState.setLastUsedExpenseCategoryId(catId);
            }
          },
          onSuccess: () async {
            await appState.refresh();
            HapticFeedback.lightImpact();
            if (!mounted) return;
            final amtStr = AppFormatters.formatAmount(
              absAmount,
              currencyCode: currencyCode,
            );
            Navigator.of(context).pop(
              _TxnSheetOutcome(
                message: 'Updated $amtStr in $catName',
                onUndo: () {
                  () async {
                    try {
                      await RMinderDatabase.instance.updateTransaction(
                        previous,
                      );
                      await appState.refresh();
                    } catch (e, st) {
                      logError(e, st);
                    }
                  }();
                },
              ),
            );
          },
        );
      } else {
        int insertedId = -1;
        await runGuardedMutation(
          context: context,
          failureMessage: 'Failed to save transaction.',
          action: () async {
            insertedId = await appState.addTransaction(
              models.Transaction(
                categoryId: catId,
                amount: signedAmount,
                date: _selectedDate,
                note: note,
              ),
              rememberExpenseCategory: isExpenseCat,
            );
          },
          onSuccess: () async {
            HapticFeedback.lightImpact();
            if (!mounted) return;
            final amtStr = AppFormatters.formatAmount(
              absAmount,
              currencyCode: currencyCode,
            );
            String msg = 'Logged $amtStr in $catName';
            if (isExpenseCat) {
              for (final exp in appState.activePeriodSummary.expenses) {
                if (exp.categoryId == catId && exp.limit > 0.005) {
                  final rem = exp.remaining;
                  if (rem >= -0.005) {
                    msg =
                        'Logged $amtStr in $catName • ${AppFormatters.formatAmount(rem.abs(), currencyCode: currencyCode)} left';
                  } else {
                    msg =
                        'Logged $amtStr in $catName • ${AppFormatters.formatAmount(rem.abs(), currencyCode: currencyCode)} over';
                  }
                  break;
                }
              }
            }
            Navigator.of(context).pop(
              _TxnSheetOutcome(
                message: msg,
                onUndo: insertedId > 0
                    ? () {
                        () async {
                          try {
                            await appState.deleteTransactionById(insertedId);
                          } catch (e, st) {
                            logError(e, st);
                          }
                        }();
                      }
                    : null,
              ),
            );
          },
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmDelete(AppState appState) async {
    final existing = widget.existing;
    if (existing == null || existing.id == null || _submitting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete transaction?'),
        content: const Text(
          'This removes the entry and updates your category and account balances.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogCtx).colorScheme.error,
              foregroundColor: Theme.of(dialogCtx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final currencyCode = appState.currencyCode;
    final catName =
        appState.categoryById[existing.categoryId]?.name ?? 'Transaction';
    final amtStr = AppFormatters.formatAmount(
      existing.amount.abs(),
      currencyCode: currencyCode,
    );

    setState(() => _submitting = true);
    try {
      await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to delete transaction.',
        action: () async {
          await appState.deleteTransactionById(existing.id!);
        },
        onSuccess: () async {
          HapticFeedback.lightImpact();
          if (!mounted) return;
          Navigator.of(context).pop(
            _TxnSheetOutcome(
              message: 'Deleted $amtStr ($catName)',
              onUndo: () {
                () async {
                  try {
                    await appState.addTransaction(
                      models.Transaction(
                        categoryId: existing.categoryId,
                        amount: existing.amount,
                        date: existing.date,
                        note: existing.note,
                      ),
                      rememberExpenseCategory: false,
                    );
                  } catch (e, st) {
                    logError(e, st);
                  }
                }();
              },
            ),
          );
        },
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final appState = Provider.of<AppState>(context);
    final currencyCode = appState.currencyCode;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final validCategories = appState.categories
        .where((c) => c.id != null)
        .toList();
    final validSelectedId =
        (_selectedCategoryId != null &&
            validCategories.any((c) => c.id == _selectedCategoryId))
        ? _selectedCategoryId
        : (validCategories.isNotEmpty ? validCategories.first.id : null);

    if (validSelectedId != _selectedCategoryId) {
      _selectedCategoryId = validSelectedId;
    }

    final isFundCategory =
        validSelectedId != null &&
        appState.fundCategoryIds.contains(validSelectedId);
    final showWithdrawalControl =
        isFundCategory || (_isEditing && widget.existing!.amount < 0);

    final recentIds = appState.recentExpenseCategoryIds
        .where((id) => appState.categoryById.containsKey(id))
        .take(5)
        .toList();

    final preview = _buildLivePreview(context, appState, validSelectedId);

    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final isToday = AppFormatters.sameDay(_selectedDate, now);
    final isYesterday = AppFormatters.sameDay(_selectedDate, yesterday);
    final isCustomDate = !isToday && !isYesterday;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEditing ? 'Edit Transaction' : 'Log Transaction',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_isEditing)
                  IconButton(
                    tooltip: 'Delete transaction',
                    onPressed: _submitting
                        ? null
                        : () => _confirmDelete(appState),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.error,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            if (validCategories.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: CompactStateBanner(
                  icon: Icons.category_outlined,
                  message:
                      'Create a budget category in the Budget tab before logging transactions.',
                ),
              )
            else ...[
              // 1. Amount-first input
              TextField(
                controller: _amountCtrl,
                focusNode: _amountFocus,
                autofocus: !_isEditing,
                textAlign: TextAlign.start,
                style: tabularAmountStyle(
                  theme.textTheme.headlineSmall?.copyWith(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: _isWithdrawal
                        ? fin.warning
                        : theme.colorScheme.onSurface,
                  ),
                ),
                decoration: InputDecoration(
                  labelText: _isWithdrawal ? 'Withdrawal amount' : 'Amount',
                  prefixText:
                      '${_isWithdrawal ? '−' : ''}${AppFormatters.inputPrefix(currencyCode)}',
                  prefixStyle: tabularAmountStyle(
                    theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: _isWithdrawal
                          ? fin.warning
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: false,
                  signed: false,
                ),
                inputFormatters: [CurrencyInputFormatter()],
              ),

              // 2. Live remaining-budget preview
              if (preview != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: preview.color,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        preview.text,
                        style: tabularAmountStyle(
                          theme.textTheme.bodySmall?.copyWith(
                            color: preview.color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],

              // 3. Withdrawal sign badge/toggle (fixes B7)
              if (showWithdrawalControl) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _isWithdrawal
                        ? fin.warningContainer
                        : fin.savingsContainer,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (_isWithdrawal ? fin.warning : fin.savings)
                          .withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isWithdrawal
                            ? Icons.remove_circle_outline_rounded
                            : Icons.add_circle_outline_rounded,
                        size: 16,
                        color: _isWithdrawal ? fin.warning : fin.savings,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isFundCategory
                              ? (_isWithdrawal
                                    ? 'Savings withdrawal (−)'
                                    : 'Savings contribution (+)')
                              : (_isWithdrawal
                                    ? 'Negative adjustment (−)'
                                    : 'Standard entry (+)'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _isWithdrawal ? fin.warning : fin.savings,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Switch.adaptive(
                        value: _isWithdrawal,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) => setState(() => _isWithdrawal = v),
                      ),
                    ],
                  ),
                ),
              ],

              // 4. Top-5 recent expense category quick-pick chips
              if (recentIds.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recentIds.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final id = recentIds[index];
                      final cat = appState.categoryById[id]!;
                      final selected = id == validSelectedId;
                      return ChoiceChip(
                        label: Text(cat.name),
                        selected: selected,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() {
                            _selectedCategoryId = id;
                            _errorText = null;
                            if (!(_isEditing && widget.existing!.amount < 0) &&
                                !appState.fundCategoryIds.contains(id)) {
                              _isWithdrawal = false;
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],

              // 5. Full Category Dropdown bound by int ID (fixes B8)
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                key: ValueKey<int?>(validSelectedId),
                initialValue: validSelectedId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: validCategories.map((cat) {
                  final id = cat.id!;
                  String suffix = '';
                  if (appState.debtCategoryIds.contains(id)) {
                    suffix = ' (Debt)';
                  } else if (appState.fundCategoryIds.contains(id)) {
                    suffix = ' (Savings)';
                  }
                  return DropdownMenuItem<int>(
                    value: id,
                    child: Text(
                      '${cat.name}$suffix',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (id) {
                  if (id == null) return;
                  setState(() {
                    _selectedCategoryId = id;
                    _errorText = null;
                    if (!(_isEditing && widget.existing!.amount < 0) &&
                        !appState.fundCategoryIds.contains(id)) {
                      _isWithdrawal = false;
                    }
                  });
                },
              ),

              // 6. 1-tap Date chips: Today | Yesterday | Pick
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Today'),
                    selected: isToday,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      final n = DateTime.now();
                      _selectedDate = n;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Yesterday'),
                    selected: isYesterday,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() {
                      final y = DateTime.now().subtract(
                        const Duration(days: 1),
                      );
                      _selectedDate = DateTime(y.year, y.month, y.day, 12, 0);
                    }),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.calendar_today_rounded, size: 14),
                    label: Text(
                      isCustomDate
                          ? AppFormatters.formatShortDate(_selectedDate)
                          : 'Pick',
                    ),
                    selected: isCustomDate,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => _pickCustomDate(),
                  ),
                ],
              ),

              // 7. Compact Note field
              const SizedBox(height: 10),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'Merchant or short description',
                ),
                maxLength: 30,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(appState),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 6),
                Text(
                  _errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 8),

              // 8. Full-width Save CTA
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  onPressed: _submitting ? null : () => _save(appState),
                  icon: Icon(
                    _isEditing ? Icons.check_rounded : Icons.add_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _isEditing ? 'Save Changes' : 'Save Transaction',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
