import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../db/rminder_database.dart';
import '../../main.dart' show TabSwitcher;
import '../../models/models.dart' as models;
import '../../providers/app_state.dart';
import '../../services/period_summary_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/currency_input_formatter.dart';
import '../../utils/formatters.dart';
import '../../utils/mutation_guard.dart';
import '../../utils/ui_intents.dart';
import '../compact_cards.dart';
import 'transaction_form_sheet.dart';

Future<T?> _showBudgetModalSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: builder,
  );
}

// ============================================================================
// 1. Income Source Form Sheet (Add / Edit / Delete)
// ============================================================================

Future<bool> showIncomeFormSheet(
  BuildContext context, {
  models.IncomeSource? existing,
}) async {
  final result = await _showBudgetModalSheet<bool>(
    context,
    builder: (_) => _IncomeFormSheet(existing: existing),
  );
  return result ?? false;
}

class _IncomeFormSheet extends StatefulWidget {
  final models.IncomeSource? existing;

  const _IncomeFormSheet({this.existing});

  @override
  State<_IncomeFormSheet> createState() => _IncomeFormSheetState();
}

class _IncomeFormSheetState extends State<_IncomeFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  String? _errorText;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _amountController = TextEditingController(
      text: widget.existing != null
          ? widget.existing!.amount.toStringAsFixed(2)
          : '0.00',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    final amount =
        double.tryParse(_amountController.text.trim().replaceAll(',', '')) ??
        0.0;

    if (name.isEmpty) {
      setState(() => _errorText = 'Enter an income source name.');
      return;
    }
    if (amount <= 0) {
      setState(() => _errorText = 'Amount must be greater than 0.');
      return;
    }

    setState(() {
      _errorText = null;
      _saving = true;
    });

    final appState = context.read<AppState>();
    final ok = await runGuardedMutation(
      context: context,
      failureMessage: _isEdit
          ? 'Failed to update income source.'
          : 'Failed to add income source.',
      action: () async {
        if (_isEdit) {
          await RMinderDatabase.instance.updateIncomeSource(
            widget.existing!.copyWith(name: name, amount: amount),
          );
        } else {
          await RMinderDatabase.instance.insertIncomeSource(
            models.IncomeSource(name: name, amount: amount),
          );
        }
        await appState.refresh();
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (mounted) Navigator.of(context).pop(true);
      },
    );

    if (!ok && mounted) {
      setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null || existing.id == null || _saving) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Delete "${existing.name}"?'),
        content: const Text(
          'This removes the income source from your active budget.',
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
    if (confirm != true || !mounted) return;

    setState(() => _saving = true);
    final appState = context.read<AppState>();
    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to delete income source.',
      action: () async {
        await RMinderDatabase.instance.deleteIncomeSource(existing.id!);
        await appState.refresh();
      },
      onSuccess: () async {
        if (mounted) Navigator.of(context).pop(true);
      },
    );
    if (!ok && mounted) {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Edit Income Source' : 'Add Income Source',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (_isEdit)
                  IconButton(
                    tooltip: 'Delete income source',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.error,
                    ),
                    onPressed: _saving ? null : _delete,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              autofocus: !_isEdit,
              maxLength: 15,
              decoration: const InputDecoration(
                labelText: 'Source Name',
                hintText: 'e.g. Salary, Freelance',
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amountController,
              decoration: InputDecoration(
                labelText: 'Monthly Amount',
                prefixText: AppFormatters.inputPrefix(currencyCode),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [CurrencyInputFormatter()],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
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
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_isEdit ? 'Save Changes' : 'Add Income'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 2. Carry-forward Income Sheet (Edit / Delete)
// ============================================================================

Future<bool> showCarryIncomeSheet(
  BuildContext context, {
  required double currentAmount,
  required DateTime periodStart,
}) async {
  final result = await _showBudgetModalSheet<bool>(
    context,
    builder: (_) => _CarryIncomeSheet(
      currentAmount: currentAmount,
      periodStart: periodStart,
    ),
  );
  return result ?? false;
}

class _CarryIncomeSheet extends StatefulWidget {
  final double currentAmount;
  final DateTime periodStart;

  const _CarryIncomeSheet({
    required this.currentAmount,
    required this.periodStart,
  });

  @override
  State<_CarryIncomeSheet> createState() => _CarryIncomeSheetState();
}

class _CarryIncomeSheetState extends State<_CarryIncomeSheet> {
  late final TextEditingController _amountController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController(
      text: widget.currentAmount.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    final amount =
        double.tryParse(_amountController.text.trim().replaceAll(',', '')) ??
        0.0;
    final key = AppFormatters.carryIncomeKey(widget.periodStart);
    final appState = context.read<AppState>();

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to save carry-forward income.',
      action: () async {
        if (amount <= 0.005) {
          await RMinderDatabase.instance.deleteSetting(key);
        } else {
          await RMinderDatabase.instance.setSetting(
            key,
            amount.toStringAsFixed(2),
          );
        }
        await appState.refresh();
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (mounted) Navigator.of(context).pop(true);
      },
    );

    if (!ok && mounted) {
      setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (_saving) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Remove carry-forward?'),
        content: const Text(
          'This removes the one-time rollover amount from this active period.',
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _saving = true);
    final key = AppFormatters.carryIncomeKey(widget.periodStart);
    final appState = context.read<AppState>();

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to remove carry-forward income.',
      action: () async {
        await RMinderDatabase.instance.deleteSetting(key);
        await appState.refresh();
      },
      onSuccess: () async {
        if (mounted) Navigator.of(context).pop(true);
      },
    );
    if (!ok && mounted) {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Carry-forward Income',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'One-time rollover for this period',
                        style: compactMutedStyle(context),
                      ),
                    ],
                  ),
                ),
                if (widget.currentAmount > 0.005)
                  IconButton(
                    tooltip: 'Remove carry-forward',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.error,
                    ),
                    onPressed: _saving ? null : _delete,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amountController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Rollover Amount',
                prefixText: AppFormatters.inputPrefix(currencyCode),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [CurrencyInputFormatter()],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('Save Rollover'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 3. Expense Category Form Sheet (Add / Reactivate / Edit / Soft or Hard Delete)
// ============================================================================

Future<bool> showCategoryFormSheet(
  BuildContext context, {
  models.BudgetCategory? existing,
}) async {
  final result = await _showBudgetModalSheet<bool>(
    context,
    builder: (_) => _CategoryFormSheet(existing: existing),
  );
  return result ?? false;
}

class _CategoryFormSheet extends StatefulWidget {
  final models.BudgetCategory? existing;

  const _CategoryFormSheet({this.existing});

  @override
  State<_CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<_CategoryFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _limitController;

  /// Null means "+ Create New Category" when adding.
  int? _selectedInactiveId;
  late double _sliderValue;
  late double _headroom;
  late double _sliderMax;
  String? _errorText;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    final summary = appState.activePeriodSummary;
    final currentLimit =
        (widget.existing != null && widget.existing!.inBudget)
            ? widget.existing!.budgetLimit
            : 0.0;

    // Headroom derived strictly from PeriodSummaryService (fixes B5).
    _headroom = (summary.zeroBased.unallocated + currentLimit).clamp(
      0.0,
      double.infinity,
    );

    final initialLimit = widget.existing?.budgetLimit ?? 0.0;
    _sliderMax = summary.income > 0.005
        ? math.max(_headroom, initialLimit)
        : math.max(10000.0, initialLimit);
    _sliderValue = initialLimit.clamp(0.0, _sliderMax).toDouble();

    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _limitController = TextEditingController(
      text: initialLimit.toStringAsFixed(2),
    );

    if (!_isEdit) {
      final inactive = _inactiveExpenseCategories(appState);
      if (inactive.isNotEmpty) {
        _selectedInactiveId = inactive.first.id;
      }
    }
  }

  List<models.BudgetCategory> _inactiveExpenseCategories(AppState appState) {
    return appState.categories
        .where(
          (c) =>
              c.id != null &&
              !c.inBudget &&
              !appState.debtCategoryIds.contains(c.id) &&
              !appState.fundCategoryIds.contains(c.id),
        )
        .toList();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _limitController.dispose();
    super.dispose();
  }

  Future<void> _syncAndRefresh(AppState appState) async {
    await appState.refresh();
    await appState.syncWidgetCategories();
    UiIntents.categoriesChangedEvent.value++;
  }

  Future<void> _save() async {
    if (_saving) return;
    final limit =
        double.tryParse(_limitController.text.trim().replaceAll(',', '')) ??
        0.0;
    if (limit <= 0) {
      setState(() => _errorText = 'Monthly limit must be greater than 0.');
      return;
    }

    final appState = context.read<AppState>();

    if (_isEdit) {
      final name = _nameController.text.trim();
      if (name.isEmpty) {
        setState(() => _errorText = 'Category name cannot be empty.');
        return;
      }
      setState(() {
        _errorText = null;
        _saving = true;
      });
      final ok = await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to update category.',
        action: () async {
          // Preserve inBudget cleanly via copyWith (fixes B5).
          await RMinderDatabase.instance.updateCategory(
            widget.existing!.copyWith(name: name, budgetLimit: limit),
          );
          await _syncAndRefresh(appState);
        },
        onSuccess: () async {
          HapticFeedback.lightImpact();
          if (mounted) Navigator.of(context).pop(true);
        },
      );
      if (!ok && mounted) setState(() => _saving = false);
      return;
    }

    // Adding a new or reactivating an existing inactive category.
    if (_selectedInactiveId == null) {
      final name = _nameController.text.trim();
      if (name.isEmpty) {
        setState(() => _errorText = 'Enter a category name.');
        return;
      }
      setState(() {
        _errorText = null;
        _saving = true;
      });
      final ok = await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to add budget category.',
        action: () async {
          await RMinderDatabase.instance.insertCategory(
            models.BudgetCategory(
              name: name,
              budgetLimit: limit,
              spent: 0,
              inBudget: true,
            ),
          );
          await _syncAndRefresh(appState);
        },
        onSuccess: () async {
          HapticFeedback.lightImpact();
          if (mounted) Navigator.of(context).pop(true);
        },
      );
      if (!ok && mounted) setState(() => _saving = false);
    } else {
      final target = appState.categoryById[_selectedInactiveId!];
      if (target == null) {
        setState(() => _errorText = 'Selected category is no longer available.');
        return;
      }
      setState(() {
        _errorText = null;
        _saving = true;
      });
      final ok = await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to add category to budget.',
        action: () async {
          await RMinderDatabase.instance.updateCategory(
            target.copyWith(budgetLimit: limit, inBudget: true),
          );
          await _syncAndRefresh(appState);
        },
        onSuccess: () async {
          HapticFeedback.lightImpact();
          if (mounted) Navigator.of(context).pop(true);
        },
      );
      if (!ok && mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeFromBudget(models.BudgetCategory category) async {
    if (_saving || category.id == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Remove "${category.name}" from budget?'),
        content: const Text(
          'Your past transactions stay safe and you can re-add this category anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _saving = true);
    final appState = context.read<AppState>();
    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to remove category from budget.',
      action: () async {
        await RMinderDatabase.instance.updateCategory(
          category.copyWith(inBudget: false),
        );
        await _syncAndRefresh(appState);
      },
      onSuccess: () async {
        if (mounted) Navigator.of(context).pop(true);
      },
    );
    if (!ok && mounted) setState(() => _saving = false);
  }

  Future<void> _permanentlyDeleteCategory(models.BudgetCategory category) async {
    if (_saving || category.id == null) return;
    final hasTransactions = await RMinderDatabase.instance
        .hasTransactionsForCategory(category.id!);
    if (!mounted) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Delete "${category.name}"?'),
        content: Text(
          hasTransactions
              ? "Past transactions in this category will also be removed. This can't be undone."
              : "This permanently removes the category. This can't be undone.",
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
    if (confirm != true || !mounted) return;

    setState(() => _saving = true);
    final appState = context.read<AppState>();
    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to delete category.',
      action: () async {
        await RMinderDatabase.instance.deleteCategoryCascade(category.id!);
        await _syncAndRefresh(appState);
      },
      onSuccess: () async {
        if (mounted) {
          final messenger = ScaffoldMessenger.maybeOf(context);
          Navigator.of(context).pop(true);
          messenger?.clearSnackBars();
          messenger?.showSnackBar(
            SnackBar(
              content: Text('Deleted "${category.name}".'),
              duration: const Duration(seconds: 3),
              behavior: SnackBarBehavior.floating,
              showCloseIcon: true,
            ),
          );
        }
      },
    );
    if (!ok && mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appState = context.watch<AppState>();
    final currencyCode = appState.currencyCode;
    final inactive = _isEdit
        ? const <models.BudgetCategory>[]
        : _inactiveExpenseCategories(appState);

    // Ensure selected inactive ID still exists if state refreshed while open.
    if (!_isEdit &&
        _selectedInactiveId != null &&
        !inactive.any((c) => c.id == _selectedInactiveId)) {
      _selectedInactiveId = inactive.isNotEmpty ? inactive.first.id : null;
    }

    final selectedInactiveCat = (!_isEdit && _selectedInactiveId != null)
        ? appState.categoryById[_selectedInactiveId!]
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Edit Budget Category' : 'Add Budget Category',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (_isEdit)
                  PopupMenuButton<String>(
                    tooltip: 'Category options',
                    onSelected: (value) {
                      if (value == 'remove') {
                        _removeFromBudget(widget.existing!);
                      } else if (value == 'delete') {
                        _permanentlyDeleteCategory(widget.existing!);
                      }
                    },
                    itemBuilder: (_) => [
                      if (widget.existing!.inBudget)
                        const PopupMenuItem(
                          value: 'remove',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.remove_circle_outline_rounded),
                            title: Text('Remove from budget'),
                          ),
                        ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.delete_outline_rounded,
                            color: theme.colorScheme.error,
                          ),
                          title: Text(
                            'Delete permanently',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (!_isEdit && inactive.isNotEmpty) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey(_selectedInactiveId),
                      initialValue: _selectedInactiveId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                      ),
                      items: [
                        ...inactive.map(
                          (c) => DropdownMenuItem<int?>(
                            value: c.id,
                            child: Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            '+ Create new category',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: _saving
                          ? null
                          : (val) => setState(() => _selectedInactiveId = val),
                    ),
                  ),
                  if (selectedInactiveCat != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Delete inactive category',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: theme.colorScheme.error,
                      ),
                      onPressed: _saving
                          ? null
                          : () => _permanentlyDeleteCategory(
                              selectedInactiveCat,
                            ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
            ],
            if (_isEdit || _selectedInactiveId == null) ...[
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                autofocus: !_isEdit && inactive.isEmpty,
                maxLength: 15,
                decoration: InputDecoration(
                  labelText: _isEdit ? 'Category Name' : 'New Category Name',
                  hintText: 'e.g. Food, Transport',
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 6),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Monthly Limit',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Available: ${AppFormatters.formatAmount(_headroom, currencyCode: currencyCode)}',
                    style: tabularAmountStyle(compactMutedStyle(context)),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if (_sliderMax > 0.005) ...[
              const SizedBox(height: 4),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 5,
                  activeTrackColor: theme.colorScheme.primary,
                  inactiveTrackColor: theme.colorScheme.surfaceContainerHighest,
                  thumbColor: theme.colorScheme.primary,
                  overlayColor: theme.colorScheme.primary.withValues(
                    alpha: 0.14,
                  ),
                ),
                child: Slider(
                  value: _sliderValue.clamp(0.0, _sliderMax),
                  min: 0,
                  max: _sliderMax,
                  onChanged: _saving
                      ? null
                      : (v) {
                          setState(() {
                            _sliderValue = v;
                            _limitController.text = v.toStringAsFixed(2);
                          });
                        },
                ),
              ),
            ] else
              const SizedBox(height: 8),
            TextField(
              controller: _limitController,
              decoration: InputDecoration(
                labelText: 'Limit Amount',
                prefixText: AppFormatters.inputPrefix(currencyCode),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [CurrencyInputFormatter()],
              textInputAction: TextInputAction.done,
              onChanged: (val) {
                final parsed =
                    double.tryParse(val.trim().replaceAll(',', '')) ?? 0.0;
                setState(() {
                  _sliderValue = parsed.clamp(0.0, _sliderMax).toDouble();
                });
              },
              onSubmitted: (_) => _save(),
            ),
            if (_headroom > 0.01) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  ActionChip(
                    label: Text(
                      'Assign all (${AppFormatters.formatAmount(_headroom, currencyCode: currencyCode)})',
                    ),
                    onPressed: _saving
                        ? null
                        : () {
                            setState(() {
                              _limitController.text = _headroom.toStringAsFixed(
                                2,
                              );
                              _sliderValue = _headroom
                                  .clamp(0.0, _sliderMax)
                                  .toDouble();
                            });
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
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_isEdit ? 'Save Limit' : 'Add to Budget'),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 4. Quick-Assign Sheet (1-Tap Assign Ready Cash -> Expense / Savings / Debt)
// ============================================================================

enum _QuickAssignTab { expenses, savings, debt }

enum _QuickAssignAction { assigned, openNewCategory, goToSavings }

class _QuickAssignResult {
  final _QuickAssignAction action;
  final String? snackMessage;

  const _QuickAssignResult(this.action, {this.snackMessage});
}

Future<bool> showQuickAssignSheet(BuildContext context) async {
  final result = await _showBudgetModalSheet<_QuickAssignResult>(
    context,
    builder: (_) => const _QuickAssignSheet(),
  );
  if (result == null || !context.mounted) return false;

  switch (result.action) {
    case _QuickAssignAction.assigned:
      if (result.snackMessage != null) {
        showUndoSnackBar(context, message: result.snackMessage!);
      }
      return true;
    case _QuickAssignAction.openNewCategory:
      return await showCategoryFormSheet(context);
    case _QuickAssignAction.goToSavings:
      TabSwitcher.of(context)?.switchTo(2);
      return false;
  }
}

class _QuickAssignSheet extends StatefulWidget {
  const _QuickAssignSheet();

  @override
  State<_QuickAssignSheet> createState() => _QuickAssignSheetState();
}

class _QuickAssignSheetState extends State<_QuickAssignSheet> {
  late final TextEditingController _amountController;
  _QuickAssignTab _tab = _QuickAssignTab.expenses;
  bool _saving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final unallocated = context
        .read<AppState>()
        .activePeriodSummary
        .zeroBased
        .unallocated;
    final initial = unallocated > 0.01 ? unallocated : 0.0;
    _amountController = TextEditingController(
      text: initial.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double get _enteredAmount =>
      double.tryParse(_amountController.text.trim().replaceAll(',', '')) ?? 0.0;

  void _setAmount(double value) {
    final safe = value < 0 ? 0.0 : value;
    setState(() {
      _errorText = null;
      _amountController.text = safe.toStringAsFixed(2);
    });
  }

  Future<void> _assignToExpense(models.BudgetCategory category) async {
    if (_saving) return;
    final amount = _enteredAmount;
    if (amount <= 0.005) {
      setState(() => _errorText = 'Enter an amount greater than 0.');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final appState = context.read<AppState>();
    final currencyCode = appState.currencyCode;

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to assign budget.',
      action: () async {
        await RMinderDatabase.instance.updateCategory(
          category.copyWith(
            budgetLimit: category.budgetLimit + amount,
            inBudget: true,
          ),
        );
        await appState.refresh();
        await appState.syncWidgetCategories();
        UiIntents.categoriesChangedEvent.value++;
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (!mounted) return;
        Navigator.of(context).pop(
          _QuickAssignResult(
            _QuickAssignAction.assigned,
            snackMessage:
                'Added ${AppFormatters.formatAmount(amount, currencyCode: currencyCode)} to ${category.name}.',
          ),
        );
      },
    );
    if (!ok && mounted) setState(() => _saving = false);
  }

  Future<void> _assignToFund(models.SinkingFund fund) async {
    if (_saving || fund.id == null) return;
    final amount = _enteredAmount;
    if (amount <= 0.005) {
      setState(() => _errorText = 'Enter an amount greater than 0.');
      return;
    }

    final remaining = (fund.targetAmount - fund.balance).clamp(
      0.0,
      double.infinity,
    );
    if (remaining <= 0.005) {
      setState(() => _errorText = '"${fund.name}" has already reached its goal.');
      return;
    }
    final contribution = math.min(amount, remaining);

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final appState = context.read<AppState>();
    final currencyCode = appState.currencyCode;

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to contribute to savings fund.',
      action: () async {
        await RMinderDatabase.instance.contributeToFund(fund, contribution);
        await appState.refresh();
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (!mounted) return;
        final newPct = fund.targetAmount > 0
            ? (((fund.balance + contribution) / fund.targetAmount) * 100)
                .clamp(0, 100)
                .round()
            : 100;
        Navigator.of(context).pop(
          _QuickAssignResult(
            _QuickAssignAction.assigned,
            snackMessage:
                'Nice! +${AppFormatters.formatAmount(contribution, currencyCode: currencyCode)} to ${fund.name} ($newPct% funded)',
          ),
        );
      },
    );
    if (!ok && mounted) setState(() => _saving = false);
  }

  Future<void> _assignToLiability(
    models.Liability liability,
    double paidThisPeriod,
  ) async {
    if (_saving || liability.id == null) return;
    final amount = _enteredAmount;
    if (amount <= 0.005) {
      setState(() => _errorText = 'Enter an amount greater than 0.');
      return;
    }
    if (liability.balance <= 0.005) {
      setState(() => _errorText = '"${liability.name}" is already paid off.');
      return;
    }

    final payAmount = math.min(amount, liability.balance);

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final appState = context.read<AppState>();
    final currencyCode = appState.currencyCode;

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to record debt payment.',
      action: () async {
        final txId = await RMinderDatabase.instance.payLiability(
          liability,
          payAmount,
        );
        final hasMinimum = liability.planned > 0.005;
        final afterPaid = paidThisPeriod + payAmount;
        final extraPortion = (hasMinimum && afterPaid > liability.planned)
            ? math.min(payAmount, afterPaid - liability.planned)
            : 0.0;
        if (extraPortion > 0.005) {
          await RMinderDatabase.instance.insertExtraPayment(
            liabilityId: liability.id!,
            amount: extraPortion,
            date: DateTime.now(),
            transactionId: txId,
          );
        }
        await appState.refresh();
      },
      onSuccess: () async {
        HapticFeedback.mediumImpact();
        if (!mounted) return;
        Navigator.of(context).pop(
          _QuickAssignResult(
            _QuickAssignAction.assigned,
            snackMessage:
                'Great boost! Paid ${AppFormatters.formatAmount(payAmount, currencyCode: currencyCode)} toward ${liability.name}.',
          ),
        );
      },
    );
    if (!ok && mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final appState = context.watch<AppState>();
    final currencyCode = appState.currencyCode;
    final summary = appState.activePeriodSummary;
    final unallocated = summary.zeroBased.unallocated.clamp(
      0.0,
      double.infinity,
    );

    final quickChips = <({String label, double amount})>[
      if (unallocated > 0.01) (label: 'All', amount: unallocated),
      if (unallocated >= 20) (label: 'Half', amount: unallocated / 2),
      if (unallocated > 50.01) (label: '50', amount: 50.0),
      if (unallocated > 100.01) (label: '100', amount: 100.0),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assign Ready Cash',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Give every ${AppFormatters.currencyForCode(currencyCode).symbol} a clear job',
                          style: compactMutedStyle(context),
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: AppFormatters.formatAmount(
                      unallocated,
                      currencyCode: currencyCode,
                    ),
                    color: theme.colorScheme.onPrimaryContainer,
                    backgroundColor: theme.colorScheme.primaryContainer,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountController,
                decoration: InputDecoration(
                  labelText: 'Amount to Assign',
                  prefixText: AppFormatters.inputPrefix(currencyCode),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: false,
                  signed: false,
                ),
                inputFormatters: [CurrencyInputFormatter()],
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
              ),
              if (quickChips.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: quickChips
                      .map(
                        (chip) => ActionChip(
                          label: Text(
                            chip.label == 'All' || chip.label == 'Half'
                                ? '${chip.label} (${AppFormatters.formatCompact(chip.amount, currencyCode: currencyCode)})'
                                : AppFormatters.formatAmount(
                                    chip.amount,
                                    currencyCode: currencyCode,
                                    decimals: 0,
                                  ),
                          ),
                          onPressed: _saving
                              ? null
                              : () => _setAmount(chip.amount),
                        ),
                      )
                      .toList(),
                ),
              ],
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
              const SizedBox(height: 12),
              CompactSegmentedBar<_QuickAssignTab>(
                selected: _tab,
                onChanged: (next) => setState(() => _tab = next),
                segments: const [
                  CompactSegment(
                    value: _QuickAssignTab.expenses,
                    label: 'Expenses',
                  ),
                  CompactSegment(
                    value: _QuickAssignTab.savings,
                    label: 'Savings',
                  ),
                  CompactSegment(
                    value: _QuickAssignTab.debt,
                    label: 'Debt',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_tab == _QuickAssignTab.expenses)
                _buildExpensesList(context, appState, summary, fin, currencyCode)
              else if (_tab == _QuickAssignTab.savings)
                _buildSavingsList(context, appState, summary, fin, currencyCode)
              else
                _buildDebtList(context, appState, summary, fin, currencyCode),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExpensesList(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
    FinanceColors fin,
    String currencyCode,
  ) {
    final rows = <Widget>[];
    for (final exp in summary.expenses) {
      final cat = appState.categoryById[exp.categoryId];
      if (cat == null || !cat.inBudget) continue;
      rows.add(
        CompactListRow(
          icon: Icons.shopping_bag_outlined,
          iconColor: exp.isOverBudget ? fin.negative : fin.expense,
          iconBackgroundColor: exp.isOverBudget
              ? fin.negativeContainer
              : fin.expenseContainer,
          title: exp.name,
          subtitle:
              '${AppFormatters.formatAmount(exp.spent, currencyCode: currencyCode)} / ${AppFormatters.formatAmount(exp.limit, currencyCode: currencyCode)}',
          trailingPrimary: '+ Assign',
          trailingPrimaryColor: Theme.of(context).colorScheme.primary,
          trailingSecondary: exp.isOverBudget
              ? '${AppFormatters.formatAmount(exp.overage, currencyCode: currencyCode)} over'
              : '${AppFormatters.formatAmount(exp.remaining.clamp(0.0, double.infinity), currencyCode: currencyCode)} left',
          trailingSecondaryColor: exp.isOverBudget ? fin.negative : null,
          onTap: _saving ? null : () => _assignToExpense(cat),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rows.isNotEmpty) ...[
          GroupedSurface(children: rows),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Create new expense category'),
          onPressed: _saving
              ? null
              : () => Navigator.of(context).pop(
                  const _QuickAssignResult(_QuickAssignAction.openNewCategory),
                ),
        ),
      ],
    );
  }

  Widget _buildSavingsList(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
    FinanceColors fin,
    String currencyCode,
  ) {
    final fundById = {
      for (final f in appState.sinkingFunds)
        if (f.id != null) f.id!: f,
    };
    final eligible = summary.savings
        .where((s) => s.remainingToTarget > 0.005 && fundById[s.fundId] != null)
        .toList();

    if (eligible.isEmpty) {
      return GroupedSurface(
        children: [
          CompactEmptyState(
            icon: Icons.savings_outlined,
            accentColor: fin.savings,
            title: 'No open savings goals',
            message: 'Create or top up a sinking fund on the Savings tab.',
            action: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(
                const _QuickAssignResult(_QuickAssignAction.goToSavings),
              ),
              child: const Text('Go to Savings'),
            ),
          ),
        ],
      );
    }

    return GroupedSurface(
      children: eligible.map((s) {
        final fund = fundById[s.fundId]!;
        final eta = s.estimatedMonthsToGoal != null
            ? ' · ${AppFormatters.formatMonthsEta(s.estimatedMonthsToGoal!)}'
            : '';
        return CompactListRow(
          icon: Icons.savings_outlined,
          iconColor: fin.savings,
          iconBackgroundColor: fin.savingsContainer,
          title: s.name,
          subtitle:
              '${AppFormatters.formatAmount(s.remainingToTarget, currencyCode: currencyCode)} to goal$eta',
          trailingPrimary: '+ Contribute',
          trailingPrimaryColor: fin.savings,
          onTap: _saving ? null : () => _assignToFund(fund),
        );
      }).toList(),
    );
  }

  Widget _buildDebtList(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
    FinanceColors fin,
    String currencyCode,
  ) {
    final liabById = {
      for (final l in appState.activeLiabilities)
        if (l.id != null) l.id!: l,
    };
    final eligible =
        summary.debts
            .where(
              (d) =>
                  !d.isArchived &&
                  d.balance > 0.005 &&
                  liabById[d.liabilityId] != null,
            )
            .toList()
          ..sort((a, b) {
            if (a.isSnowballFocus != b.isSnowballFocus) {
              return a.isSnowballFocus ? -1 : 1;
            }
            return a.balance.compareTo(b.balance);
          });

    if (eligible.isEmpty) {
      return GroupedSurface(
        children: [
          CompactEmptyState(
            icon: Icons.celebration_outlined,
            accentColor: fin.positive,
            title: 'Debt-free!',
            message: 'No active liabilities need extra payments right now.',
          ),
        ],
      );
    }

    return GroupedSurface(
      children: eligible.map((d) {
        final liab = liabById[d.liabilityId]!;
        return CompactListRow(
          icon: Icons.credit_card_outlined,
          iconColor: fin.debt,
          iconBackgroundColor: fin.debtContainer,
          title: d.name,
          titleBadge: d.isSnowballFocus
              ? StatusPill(
                  label: 'Focus',
                  color: fin.debt,
                  backgroundColor: fin.debtContainer,
                )
              : null,
          subtitle:
              'Balance ${AppFormatters.formatAmount(d.balance, currencyCode: currencyCode)}',
          trailingPrimary: 'Pay extra',
          trailingPrimaryColor: fin.debt,
          onTap: _saving
              ? null
              : () => _assignToLiability(liab, d.paidThisPeriod),
        );
      }).toList(),
    );
  }
}

// ============================================================================
// 5. Category Action Sheet (+ Log Expense primary, Edit Limit, Remove)
// ============================================================================

enum _CategoryActionChoice { logExpense, editLimit, removeFromBudget }

Future<void> showCategoryActionSheet(
  BuildContext context, {
  required models.BudgetCategory category,
  required double spent,
}) async {
  final choice = await _showBudgetModalSheet<_CategoryActionChoice>(
    context,
    builder: (_) => _CategoryActionSheet(category: category, spent: spent),
  );
  if (choice == null || !context.mounted) return;

  switch (choice) {
    case _CategoryActionChoice.logExpense:
      await showTransactionFormSheet(
        context,
        initialCategoryId: category.id,
      );
      break;
    case _CategoryActionChoice.editLimit:
      await showCategoryFormSheet(context, existing: category);
      break;
    case _CategoryActionChoice.removeFromBudget:
      await _confirmRemoveCategoryFromBudget(context, category);
      break;
  }
}

Future<void> _confirmRemoveCategoryFromBudget(
  BuildContext context,
  models.BudgetCategory category,
) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text('Remove "${category.name}" from budget?'),
      content: const Text(
        'Your past transactions stay safe and you can add this category back anytime.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  if (confirm != true || !context.mounted) return;

  final appState = context.read<AppState>();
  await runGuardedMutation(
    context: context,
    failureMessage: 'Failed to remove category from budget.',
    action: () async {
      await RMinderDatabase.instance.updateCategory(
        category.copyWith(inBudget: false),
      );
      await appState.refresh();
      await appState.syncWidgetCategories();
      UiIntents.categoriesChangedEvent.value++;
    },
    onSuccess: () async {
      if (!context.mounted) return;
      showUndoSnackBar(
        context,
        message: 'Removed "${category.name}" from active budget.',
      );
    },
  );
}

class _CategoryActionSheet extends StatefulWidget {
  final models.BudgetCategory category;
  final double spent;

  const _CategoryActionSheet({
    required this.category,
    required this.spent,
  });

  @override
  State<_CategoryActionSheet> createState() => _CategoryActionSheetState();
}

class _CategoryActionSheetState extends State<_CategoryActionSheet> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );

    final limit = widget.category.budgetLimit;
    final spent = widget.spent;
    final remaining = limit - spent;
    final isOver = remaining < -0.01;
    final progress = limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
    final isNear = !isOver && limit > 0 && (spent / limit) >= 0.85;
    final pct = limit > 0 ? ((spent / limit) * 100).round() : 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CategoryIconBadge(
                icon: Icons.shopping_bag_outlined,
                color: isOver ? fin.negative : fin.expense,
                backgroundColor: isOver
                    ? fin.negativeContainer
                    : fin.expenseContainer,
                size: 36,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.category.name,
                      style: theme.textTheme.titleLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${AppFormatters.formatAmount(spent, currencyCode: currencyCode)} / ${AppFormatters.formatAmount(limit, currencyCode: currencyCode)} · $pct%',
                      style: tabularAmountStyle(compactMutedStyle(context)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isOver
                        ? '-${AppFormatters.formatAmount(remaining.abs(), currencyCode: currencyCode)}'
                        : AppFormatters.formatAmount(
                            remaining.clamp(0.0, double.infinity),
                            currencyCode: currencyCode,
                          ),
                    style: tabularAmountStyle(
                      theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isOver ? fin.negative : fin.positive,
                      ),
                    ),
                  ),
                  Text(
                    isOver ? 'over plan' : 'left',
                    style: compactMutedStyle(context),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppProgressBar(
            value: progress,
            height: 5,
            color: isOver
                ? fin.negative
                : isNear
                ? fin.warning
                : theme.colorScheme.primary,
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            icon: const Icon(Icons.add_rounded, size: 19),
            label: const Text('Log Expense'),
            onPressed: () =>
                Navigator.of(context).pop(_CategoryActionChoice.logExpense),
          ),
          const SizedBox(height: 10),
          GroupedSurface(
            dividerIndent: 48,
            children: [
              CompactListRow(
                icon: Icons.tune_rounded,
                iconColor: theme.colorScheme.primary,
                title: 'Edit Limit',
                subtitle: 'Adjust monthly budget or rename',
                trailingWidget: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onTap: () =>
                    Navigator.of(context).pop(_CategoryActionChoice.editLimit),
              ),
              CompactListRow(
                icon: Icons.remove_circle_outline_rounded,
                iconColor: theme.colorScheme.error,
                iconBackgroundColor: fin.negativeContainer,
                title: 'Remove from Budget',
                subtitle: 'Keeps past transactions safe',
                onTap: () => Navigator.of(
                  context,
                ).pop(_CategoryActionChoice.removeFromBudget),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
