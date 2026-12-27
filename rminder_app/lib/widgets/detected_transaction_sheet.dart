import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/models.dart' as models;
import '../providers/app_state.dart';
import '../services/notification_capture_service.dart';
import '../services/transaction_notification_parser.dart';
import '../theme/app_theme.dart';
import '../utils/currency_input_formatter.dart';
import '../utils/formatters.dart';
import '../utils/logger.dart';
import '../utils/mutation_guard.dart';
import 'compact_cards.dart';

/// Opens a pre-filled modal bottom sheet to review and save a detected TnG / bank transaction.
/// Returns `true` if the transaction was saved, `false` if dismissed/cancelled.
Future<bool> showRecordDetectedTransactionSheet(
  BuildContext context,
  DetectedTransaction detected,
) async {
  final appState = Provider.of<AppState>(context, listen: false);
  if (appState.categories.isEmpty) {
    await appState.loadAllData();
  }
  final suggestedCategoryId = await NotificationCaptureService.instance
      .getSuggestedCategoryId(detected);
  if (!context.mounted) return false;

  final outcome = await showModalBottomSheet<_DetectedSaveOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _DetectedTransactionSheet(
      detected: detected,
      suggestedCategoryId: suggestedCategoryId,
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

class _DetectedSaveOutcome {
  final String message;
  final VoidCallback? onUndo;

  const _DetectedSaveOutcome({required this.message, this.onUndo});
}

class _DetectedTransactionSheet extends StatefulWidget {
  final DetectedTransaction detected;
  final int? suggestedCategoryId;

  const _DetectedTransactionSheet({
    required this.detected,
    this.suggestedCategoryId,
  });

  @override
  State<_DetectedTransactionSheet> createState() =>
      _DetectedTransactionSheetState();
}

class _DetectedTransactionSheetState extends State<_DetectedTransactionSheet> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late DateTime _selectedDate;
  int? _selectedCategoryId;
  bool _wasAutoSuggested = false;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.detected.amount.toStringAsFixed(2),
    );
    _noteCtrl = TextEditingController(text: widget.detected.suggestedNote);
    _selectedDate = widget.detected.timestamp;
    _amountCtrl.addListener(_onAmountChanged);

    final state = Provider.of<AppState>(context, listen: false);
    if (state.categories.isNotEmpty) {
      if (widget.suggestedCategoryId != null &&
          state.categoryById.containsKey(widget.suggestedCategoryId)) {
        _selectedCategoryId = widget.suggestedCategoryId;
        _wasAutoSuggested = true;
      } else {
        _selectedCategoryId = _resolveFallbackExpenseCategoryId(state);
      }
    }
  }

  void _onAmountChanged() {
    if (mounted) {
      setState(() {
        if (_errorText != null) _errorText = null;
      });
    }
  }

  int? _resolveFallbackExpenseCategoryId(AppState state) {
    bool isActiveExpense(int id) {
      final cat = state.categoryById[id];
      return cat != null &&
          cat.inBudget &&
          !state.debtCategoryIds.contains(id) &&
          !state.fundCategoryIds.contains(id);
    }

    if (state.lastUsedExpenseCategoryId != null &&
        isActiveExpense(state.lastUsedExpenseCategoryId!)) {
      return state.lastUsedExpenseCategoryId;
    }
    for (final c in state.categories) {
      final id = c.id;
      if (id != null && isActiveExpense(id)) {
        return id;
      }
    }
    return state.categories.first.id;
  }

  @override
  void dispose() {
    _amountCtrl.removeListener(_onAmountChanged);
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  double get _parsedAmount =>
      double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;

  ({String text, Color color})? _buildRemainingPreview(
    BuildContext context,
    AppState state,
    int? categoryId,
  ) {
    if (categoryId == null) return null;
    final fin = context.financeColors;
    final currencyCode = state.currencyCode;
    final amt = _parsedAmount;
    for (final exp in state.activePeriodSummary.expenses) {
      if (exp.categoryId != categoryId || exp.limit <= 0.005) continue;
      final remaining = exp.limit - (exp.spent + amt);
      if (remaining >= -0.005) {
        return (
          text:
              '${exp.name}: ${AppFormatters.formatAmount(remaining.abs(), currencyCode: currencyCode)} left after this',
          color: remaining <= exp.limit * 0.15 ? fin.warning : fin.positive,
        );
      }
      return (
        text:
            '${exp.name}: ${AppFormatters.formatAmount(remaining.abs(), currencyCode: currencyCode)} over plan after this',
        color: fin.negative,
      );
    }
    return null;
  }

  Future<void> _save(AppState appState) async {
    if (_submitting) return;
    final amount = _parsedAmount;
    final catId = _selectedCategoryId;
    if (catId == null || !appState.categoryById.containsKey(catId)) {
      setState(() => _errorText = 'Please select a category.');
      return;
    }
    if (amount <= 0) {
      setState(() => _errorText = 'Amount must be greater than 0.');
      return;
    }
    if (_errorText != null) {
      setState(() => _errorText = null);
    }

    final catName = appState.categoryById[catId]?.name ?? 'Category';
    final currencyCode = appState.currencyCode;
    int insertedId = -1;

    setState(() => _submitting = true);
    try {
      await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to save detected transaction.',
        action: () async {
          insertedId = await appState.addTransaction(
            models.Transaction(
              categoryId: catId,
              amount: amount,
              date: _selectedDate,
              note: _noteCtrl.text.trim().isEmpty
                  ? null
                  : _noteCtrl.text.trim(),
            ),
          );
          await NotificationCaptureService.instance.rememberMerchantCategory(
            widget.detected,
            catId,
          );
          await NotificationCaptureService.instance.dismissPending(
            widget.detected.id,
          );
        },
        onSuccess: () async {
          HapticFeedback.lightImpact();
          if (!mounted) return;
          final amtStr = AppFormatters.formatAmount(
            amount,
            currencyCode: currencyCode,
          );
          Navigator.of(context).pop(
            _DetectedSaveOutcome(
              message: 'Recorded $amtStr in $catName',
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
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _dismiss() async {
    await NotificationCaptureService.instance.dismissPending(
      widget.detected.id,
    );
    if (mounted) {
      Navigator.of(context).pop(null);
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

    final recentIds = appState.recentExpenseCategoryIds
        .where((id) => appState.categoryById.containsKey(id))
        .take(5)
        .toList();
    final preview = _buildRemainingPreview(context, appState, validSelectedId);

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
            Row(
              children: [
                CategoryIconBadge(
                  icon: Icons.notifications_active_outlined,
                  color: theme.colorScheme.primary,
                  size: 36,
                  iconSize: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Record Detected Payment',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusPill(
                            label: widget.detected.sourceName,
                            color: theme.colorScheme.primary,
                          ),
                          if (_wasAutoSuggested)
                            StatusPill(
                              label: 'Remembered ✓',
                              color: fin.positive,
                              backgroundColor: fin.positiveContainer,
                              icon: Icons.auto_awesome_rounded,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.detected.rawText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.65,
                    ),
                  ),
                ),
                child: Text(
                  widget.detected.rawText,
                  style: compactMutedStyle(context),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (validCategories.isEmpty)
              const CompactStateBanner(
                message:
                    'No categories found yet. Create a budget category in the Budget tab first.',
                icon: Icons.category_outlined,
              )
            else ...[
              // Amount field (amount-first)
              TextField(
                controller: _amountCtrl,
                style: tabularAmountStyle(
                  theme.textTheme.headlineSmall?.copyWith(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: AppFormatters.inputPrefix(currencyCode),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: false,
                  signed: false,
                ),
                inputFormatters: [CurrencyInputFormatter()],
              ),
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

              // Quick-pick recent expense chips
              if (recentIds.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: recentIds.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final id = recentIds[index];
                      final cat = appState.categoryById[id]!;
                      return ChoiceChip(
                        label: Text(cat.name),
                        selected: id == validSelectedId,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() {
                          _selectedCategoryId = id;
                          _wasAutoSuggested = false;
                          _errorText = null;
                        }),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                key: ValueKey<int?>(validSelectedId),
                initialValue: validSelectedId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: validCategories
                    .map(
                      (cat) => DropdownMenuItem<int>(
                        value: cat.id!,
                        child: Text(
                          cat.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (id) {
                  if (id == null) return;
                  setState(() {
                    _selectedCategoryId = id;
                    _wasAutoSuggested = false;
                    _errorText = null;
                  });
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Merchant / Note (optional)',
                ),
                maxLength: 30,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('Today'),
                    selected: isToday,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) =>
                        setState(() => _selectedDate = DateTime.now()),
                  ),
                  ChoiceChip(
                    label: const Text('Yesterday'),
                    selected: isYesterday,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      final y = DateTime.now().subtract(
                        const Duration(days: 1),
                      );
                      setState(
                        () => _selectedDate = DateTime(
                          y.year,
                          y.month,
                          y.day,
                          12,
                          0,
                        ),
                      );
                    },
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
                    onSelected: (_) async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null && mounted) {
                        setState(() => _selectedDate = picked);
                      }
                    },
                  ),
                ],
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _submitting ? null : _dismiss,
                    child: const Text('Ignore'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 44,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Save Transaction'),
                      onPressed: (validCategories.isEmpty || _submitting)
                          ? null
                          : () => _save(appState),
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
