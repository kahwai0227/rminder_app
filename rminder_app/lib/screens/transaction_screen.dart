import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../db/rminder_database.dart';
import '../models/models.dart' as models;
import '../utils/logger.dart';
import '../utils/currency_input_formatter.dart';
import '../utils/mutation_guard.dart';
import '../services/notification_capture_service.dart';
import '../services/transaction_notification_parser.dart';
import '../theme/app_theme.dart';
import '../widgets/compact_cards.dart';
import '../widgets/detected_transaction_sheet.dart';
import '../main.dart' show buildGlobalAppBarActions;
import 'notification_capture_screen.dart';

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key});
  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  bool _hideDebt = false;
  final ScrollController _txScroll = ScrollController();
  models.BudgetCategory? _filterCategory;
  DateTime? _filterSingleDate;
  DateTime? _filterStartDate;
  DateTime? _filterEndDate;
  DateTime? _filterMonthDate;
  double? _filterMinAmount;
  double? _filterMaxAmount;

  String _formatFriendlyDate(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateOnly = DateTime(d.year, d.month, d.day);
    final diff = today.difference(dateOnly).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final wd = weekdays[d.weekday - 1];
    final mon = months[d.month - 1];
    if (d.year == now.year) {
      return '$wd, ${d.day} $mon';
    }
    return '$wd, ${d.day} $mon ${d.year}';
  }

  String _formatShortDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final day = d.day;
    final mon = months[d.month - 1];
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '$day $mon $yy';
  }

  String _formatMonthYear(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final mon = months[d.month - 1];
    final yy = (d.year % 100).toString().padLeft(2, '0');
    return '$mon $yy';
  }

  @override
  void dispose() {
    _txScroll.dispose();
    super.dispose();
  }

  List<models.Transaction> _getFilteredTransactions(AppState state) {
    final debtCategoryIds = state.liabilities
        .map((l) => l.budgetCategoryId)
        .toSet();
    return state.transactions.where((txn) {
      final byCategory =
          _filterCategory == null || txn.categoryId == _filterCategory!.id;
      final byDebt = !_hideDebt || !debtCategoryIds.contains(txn.categoryId);
      bool byDate = true;
      if (_filterSingleDate != null) {
        byDate =
            txn.date.year == _filterSingleDate!.year &&
            txn.date.month == _filterSingleDate!.month &&
            txn.date.day == _filterSingleDate!.day;
      } else if (_filterStartDate != null && _filterEndDate != null) {
        byDate =
            !txn.date.isBefore(_filterStartDate!) &&
            !txn.date.isAfter(_filterEndDate!);
      } else if (_filterMonthDate != null) {
        byDate =
            txn.date.year == _filterMonthDate!.year &&
            txn.date.month == _filterMonthDate!.month;
      }
      bool byAmount = true;
      if (_filterMinAmount != null) {
        byAmount = txn.amount >= _filterMinAmount!;
      }
      if (_filterMaxAmount != null) {
        byAmount = byAmount && txn.amount <= _filterMaxAmount!;
      }
      return byCategory && byDebt && byDate && byAmount;
    }).toList();
  }

  bool _isSinkingFundCategory(AppState state, int categoryId) =>
      state.sinkingFunds.any((f) => f.budgetCategoryId == categoryId);

  (String display, bool isPositive) _signedAmountForDisplay(
    AppState state,
    models.Transaction t,
  ) {
    const symbol = '₹';
    if (_isSinkingFundCategory(state, t.categoryId)) {
      final isPos = t.amount >= 0;
      final v = t.amount.abs().toStringAsFixed(2);
      return (isPos ? '+$symbol$v' : '-$symbol$v', isPos);
    }
    final v = t.amount.abs().toStringAsFixed(2);
    return ('-$symbol$v', false);
  }

  (String label, Color color, Color bgColor, IconData icon) _movementStyle(
    BuildContext context,
    AppState state,
    models.Transaction t,
  ) {
    final fin = context.financeColors;
    final isDebt = state.liabilities.any(
      (l) => l.budgetCategoryId == t.categoryId,
    );
    if (isDebt) {
      final isPos = t.amount >= 0;
      return (
        isPos ? 'Debt payment' : 'Debt adjustment',
        isPos ? fin.debt : fin.negative,
        isPos ? fin.debtContainer : fin.negativeContainer,
        Icons.credit_card_outlined,
      );
    }
    final isSaving = _isSinkingFundCategory(state, t.categoryId);
    if (isSaving) {
      final isPos = t.amount >= 0;
      return (
        isPos ? 'Savings contribution' : 'Savings withdrawal',
        isPos ? fin.savings : fin.negative,
        isPos ? fin.savingsContainer : fin.negativeContainer,
        Icons.savings_outlined,
      );
    }
    return (
      'Expense',
      fin.expense,
      fin.expenseContainer,
      Icons.shopping_bag_outlined,
    );
  }

  List<Widget> _buildGroupedTransactionWidgets(
    BuildContext context,
    AppState state,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final txns = List<models.Transaction>.from(_getFilteredTransactions(state));
    txns.sort((a, b) {
      final d = b.date.compareTo(a.date);
      if (d != 0) return d;
      final aid = a.id ?? -1;
      final bid = b.id ?? -1;
      return bid.compareTo(aid);
    });

    // Group transactions by date preserving descending order
    final List<DateTime> orderedDates = [];
    final Map<DateTime, List<models.Transaction>> byDate = {};
    for (final t in txns) {
      final dateOnly = DateTime(t.date.year, t.date.month, t.date.day);
      if (!byDate.containsKey(dateOnly)) {
        orderedDates.add(dateOnly);
        byDate[dateOnly] = [];
      }
      byDate[dateOnly]!.add(t);
    }

    final List<Widget> children = [];
    for (final dateOnly in orderedDates) {
      final dayTxns = byDate[dateOnly]!;
      double dayTotal = 0.0;
      for (final t in dayTxns) {
        if (_isSinkingFundCategory(state, t.categoryId)) {
          dayTotal += t.amount;
        } else {
          dayTotal -= t.amount.abs();
        }
      }
      final dayTotalStr = dayTotal >= 0
          ? '+₹${dayTotal.toStringAsFixed(2)}'
          : '-₹${dayTotal.abs().toStringAsFixed(2)}';

      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _formatFriendlyDate(dateOnly),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                dayTotalStr,
                style: tabularAmountStyle(
                  theme.textTheme.labelMedium?.copyWith(
                    color: dayTotal >= 0 ? fin.positive : theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

      children.add(
        CompactSectionCard(
          padding: EdgeInsets.zero,
          margin: const EdgeInsets.only(bottom: 12),
          child: Column(
            children: [
              for (var i = 0; i < dayTxns.length; i++) ...[
                _buildTransactionRow(context, state, dayTxns[i]),
                if (i < dayTxns.length - 1)
                  const Divider(indent: 66, endIndent: 14),
              ],
            ],
          ),
        ),
      );
    }

    return children;
  }

  Widget _buildTransactionRow(
    BuildContext context,
    AppState state,
    models.Transaction t,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final cat = state.categories.firstWhere(
      (c) => c.id == t.categoryId,
      orElse: () => models.BudgetCategory(
        id: -1,
        name: 'Unknown',
        budgetLimit: 0,
        spent: 0,
      ),
    );
    final (displayAmount, isPositive) = _signedAmountForDisplay(state, t);
    final amountColor = isPositive ? fin.positive : theme.colorScheme.onSurface;
    final (movementLabel, movementColor, movementBg, leadingIcon) =
        _movementStyle(context, state, t);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showEditTransactionDialog(state, t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CategoryIconBadge(
                icon: leadingIcon,
                color: movementColor,
                backgroundColor: movementBg,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(
                          label: movementLabel,
                          color: movementColor,
                          backgroundColor: movementBg,
                        ),
                        if (t.note != null && t.note!.trim().isNotEmpty)
                          Text(
                            t.note!.trim(),
                            style: compactMutedStyle(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                displayAmount,
                style: tabularAmountStyle(
                  theme.textTheme.titleMedium?.copyWith(
                    color: amountColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                iconSize: 20,
                padding: EdgeInsets.zero,
                tooltip: 'Actions',
                onSelected: (value) {
                  if (value == 'edit') {
                    _showEditTransactionDialog(state, t);
                  } else if (value == 'delete') {
                    _confirmDeleteTransaction(t);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.delete_outline),
                      title: Text('Delete'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _clearAllFilters() {
    setState(() {
      _filterCategory = null;
      _filterSingleDate = null;
      _filterStartDate = null;
      _filterEndDate = null;
      _filterMonthDate = null;
      _filterMinAmount = null;
      _filterMaxAmount = null;
      _hideDebt = false;
    });
  }

  Widget _buildActiveFilterChips(BuildContext context) {
    final chips = <Widget>[];
    if (_filterCategory != null) {
      chips.add(
        InputChip(
          label: Text(_filterCategory!.name),
          onDeleted: () => setState(() => _filterCategory = null),
        ),
      );
    }
    if (_hideDebt) {
      chips.add(
        InputChip(
          label: const Text('Hide debt'),
          onDeleted: () => setState(() => _hideDebt = false),
        ),
      );
    }
    if (_filterSingleDate != null) {
      chips.add(
        InputChip(
          label: Text(_formatShortDate(_filterSingleDate!)),
          onDeleted: () => setState(() => _filterSingleDate = null),
        ),
      );
    } else if (_filterStartDate != null && _filterEndDate != null) {
      chips.add(
        InputChip(
          label: Text(
            '${_formatShortDate(_filterStartDate!)} – ${_formatShortDate(_filterEndDate!)}',
          ),
          onDeleted: () => setState(() {
            _filterStartDate = null;
            _filterEndDate = null;
          }),
        ),
      );
    } else if (_filterMonthDate != null) {
      chips.add(
        InputChip(
          label: Text(_formatMonthYear(_filterMonthDate!)),
          onDeleted: () => setState(() => _filterMonthDate = null),
        ),
      );
    }
    if (_filterMinAmount != null || _filterMaxAmount != null) {
      final minLabel = _filterMinAmount != null
          ? '₹${_filterMinAmount!.toStringAsFixed(0)}'
          : '0';
      final maxLabel = _filterMaxAmount != null
          ? '₹${_filterMaxAmount!.toStringAsFixed(0)}'
          : '∞';
      chips.add(
        InputChip(
          label: Text('$minLabel – $maxLabel'),
          onDeleted: () => setState(() {
            _filterMinAmount = null;
            _filterMaxAmount = null;
          }),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final chip in chips)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: chip,
                    ),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: _clearAllFilters,
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  int _activeFilterCount() {
    var count = 0;
    if (_filterCategory != null) count++;
    if (_filterSingleDate != null) count++;
    if (_filterStartDate != null || _filterEndDate != null) count++;
    if (_filterMonthDate != null) count++;
    if (_filterMinAmount != null || _filterMaxAmount != null) count++;
    if (_hideDebt) count++;
    return count;
  }

  Future<void> _showAddTransactionDialog(AppState state) async {
    models.BudgetCategory? selectedCategory = state.categories.isNotEmpty
        ? state.categories[0]
        : null;
    final amountController = TextEditingController(text: '0.00');
    final noteController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Transaction'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatefulBuilder(
                builder: (context, setDialogState) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<models.BudgetCategory>(
                        initialValue: selectedCategory,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        items: state.categories
                            .map(
                              (cat) => DropdownMenuItem(
                                value: cat,
                                child: Text(cat.name),
                              ),
                            )
                            .toList(),
                        onChanged: (cat) =>
                            setDialogState(() => selectedCategory = cat),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: amountController,
                        decoration: const InputDecoration(
                          labelText: 'Amount',
                          prefixText: '₹ ',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: false,
                          signed: false,
                        ),
                        inputFormatters: [CurrencyInputFormatter()],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: noteController,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                        ),
                        maxLength: 30,
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      if (noteController.text.length >= 30)
                        const Padding(
                          padding: EdgeInsets.only(left: 4.0),
                          child: Text(
                            'Maximum characters reached',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setDialogState(() => selectedDate = picked);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12.0,
                            vertical: 8.0,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Day: ${_formatShortDate(selectedDate)}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount =
                  double.tryParse(
                    amountController.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              final catId = selectedCategory?.id;
              if (catId == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please select a category.')),
                );
                return;
              }
              if (amount <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Amount must be greater than 0.'),
                  ),
                );
                return;
              }
              await runGuardedMutation(
                context: context,
                failureMessage: 'Failed to add transaction.',
                action: () async {
                  await RMinderDatabase.instance.insertTransaction(
                    models.Transaction(
                      categoryId: catId,
                      amount: amount,
                      date: selectedDate,
                      note: noteController.text.trim().isEmpty
                          ? null
                          : noteController.text.trim(),
                    ),
                  );
                },
                onSuccess: () async {
                  await Provider.of<AppState>(context, listen: false).refresh();
                  if (context.mounted) Navigator.pop(context);
                },
              );
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _showEditTransactionDialog(
    AppState state,
    models.Transaction txn,
  ) async {
    models.BudgetCategory? selectedCategory = state.categories.firstWhere(
      (c) => c.id == txn.categoryId,
      orElse: () => state.categories.isNotEmpty
          ? state.categories[0]
          : models.BudgetCategory(
              id: -1,
              name: 'N/A',
              budgetLimit: 0,
              spent: 0,
            ),
    );
    final amountController = TextEditingController(
      text: txn.amount.toStringAsFixed(2),
    );
    final noteController = TextEditingController(text: txn.note ?? '');
    DateTime selectedDate = txn.date;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Transaction'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatefulBuilder(
                builder: (context, setDialogState) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<models.BudgetCategory>(
                        initialValue: selectedCategory,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        items: state.categories
                            .map(
                              (cat) => DropdownMenuItem(
                                value: cat,
                                child: Text(cat.name),
                              ),
                            )
                            .toList(),
                        onChanged: (cat) =>
                            setDialogState(() => selectedCategory = cat),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: amountController,
                        decoration: const InputDecoration(
                          labelText: 'Amount',
                          prefixText: '₹ ',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: false,
                          signed: false,
                        ),
                        inputFormatters: [CurrencyInputFormatter()],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: noteController,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                        ),
                        maxLength: 30,
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      if (noteController.text.length >= 30)
                        const Padding(
                          padding: EdgeInsets.only(left: 4.0),
                          child: Text(
                            'Maximum characters reached',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setDialogState(() => selectedDate = picked);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12.0,
                            vertical: 8.0,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Day: ${_formatShortDate(selectedDate)}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount =
                  double.tryParse(
                    amountController.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              final catId = selectedCategory?.id;
              if (catId == null || catId == -1) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please select a category.')),
                );
                return;
              }
              if (amount <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Amount must be greater than 0.'),
                  ),
                );
                return;
              }
              await runGuardedMutation(
                context: context,
                failureMessage: 'Failed to update transaction.',
                action: () async {
                  await RMinderDatabase.instance.updateTransaction(
                    models.Transaction(
                      id: txn.id,
                      categoryId: catId,
                      amount: amount,
                      date: selectedDate,
                      note: noteController.text.trim().isEmpty
                          ? null
                          : noteController.text.trim(),
                    ),
                  );
                },
                onSuccess: () async {
                  await Provider.of<AppState>(context, listen: false).refresh();
                  if (context.mounted) Navigator.pop(context);
                },
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteTransaction(models.Transaction txn) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Transaction'),
        content: const Text(
          'Are you sure you want to delete this transaction?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to delete transaction.',
        action: () async {
          await RMinderDatabase.instance.deleteTransaction(txn.id!);
        },
        onSuccess: () async {
          await Provider.of<AppState>(context, listen: false).refresh();
        },
      );
    }
  }

  Future<void> _showFilterDialog(AppState state) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        models.BudgetCategory? tempCategory = _filterCategory;
        DateTime? tempSingleDate = _filterSingleDate;
        DateTime? tempStartDate = _filterStartDate;
        DateTime? tempEndDate = _filterEndDate;
        DateTime? tempMonthDate = _filterMonthDate;
        double? tempMinAmount = _filterMinAmount;
        double? tempMaxAmount = _filterMaxAmount;
        bool tempHideDebt = _hideDebt;
        String dateMode = (tempSingleDate != null)
            ? 'single'
            : (tempStartDate != null || tempEndDate != null)
            ? 'range'
            : (tempMonthDate != null)
            ? 'month'
            : 'none';

        final now = DateTime.now();
        final List<DateTime> monthOptions = List.generate(24, (i) {
          final base = DateTime(now.year, now.month - i, 1);
          return DateTime(base.year, base.month, 1);
        });

        double minAvail = 0;
        double maxAvail = 1000;
        if (state.transactions.isNotEmpty) {
          final amts = state.transactions.map((t) => t.amount).toList();
          minAvail = amts.reduce((a, b) => a < b ? a : b);
          maxAvail = amts.reduce((a, b) => a > b ? a : b);
          if (maxAvail <= minAvail) maxAvail = minAvail + 1;
        }
        double currentMin = (tempMinAmount ?? minAvail).clamp(
          minAvail,
          maxAvail,
        );
        double currentMax = (tempMaxAmount ?? maxAvail).clamp(
          currentMin,
          maxAvail,
        );
        RangeValues amountRange = RangeValues(currentMin, currentMax);
        final TextEditingController minAmountController = TextEditingController(
          text: amountRange.start.toStringAsFixed(0),
        );
        final TextEditingController maxAmountController = TextEditingController(
          text: amountRange.end.toStringAsFixed(0),
        );

        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Customize Filter'),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 520,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<models.BudgetCategory?>(
                      initialValue: tempCategory,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                      ),
                      isExpanded: true,
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All Categories'),
                        ),
                        ...state.categories.map(
                          (c) =>
                              DropdownMenuItem(value: c, child: Text(c.name)),
                        ),
                      ],
                      onChanged: (cat) =>
                          setDialogState(() => tempCategory = cat),
                    ),
                    const SizedBox(height: 8),
                    FilterChip(
                      label: const Text('Hide Debt'),
                      selected: tempHideDebt,
                      onSelected: (v) => setDialogState(() => tempHideDebt = v),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        ChoiceChip(
                          label: const Text('Day'),
                          selected: dateMode == 'single',
                          onSelected: (_) {
                            setDialogState(() {
                              dateMode = 'single';
                              tempSingleDate = DateTime.now();
                              tempStartDate = null;
                              tempEndDate = null;
                              tempMonthDate = null;
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Range'),
                          selected: dateMode == 'range',
                          onSelected: (_) {
                            setDialogState(() {
                              dateMode = 'range';
                              tempSingleDate = null;
                              tempStartDate = DateTime(now.year, now.month, 1);
                              tempEndDate = now;
                              tempMonthDate = null;
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Month'),
                          selected: dateMode == 'month',
                          onSelected: (_) {
                            setDialogState(() {
                              dateMode = 'month';
                              tempSingleDate = null;
                              tempStartDate = null;
                              tempEndDate = null;
                              tempMonthDate =
                                  tempMonthDate ?? monthOptions.first;
                            });
                          },
                        ),
                      ],
                    ),
                    if (dateMode == 'single')
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: tempSingleDate ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            setDialogState(() => tempSingleDate = picked);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12.0,
                            vertical: 8.0,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                tempSingleDate == null
                                    ? 'Pick a day'
                                    : 'Day: ${_formatShortDate(tempSingleDate!)}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (dateMode == 'range')
                      InkWell(
                        onTap: () async {
                          final start =
                              tempStartDate ?? DateTime(now.year, now.month, 1);
                          final end = tempEndDate ?? now;
                          final pickedRange = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                            initialDateRange: DateTimeRange(
                              start: start,
                              end: end,
                            ),
                            initialEntryMode: DatePickerEntryMode.calendarOnly,
                          );
                          if (pickedRange != null) {
                            setDialogState(() {
                              tempStartDate = pickedRange.start;
                              tempEndDate = pickedRange.end;
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12.0,
                            vertical: 8.0,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.date_range,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Date Range: '
                                  '${_formatShortDate((tempStartDate ?? DateTime(now.year, now.month, 1)))}'
                                  ' - '
                                  '${_formatShortDate((tempEndDate ?? now))}',
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (dateMode == 'month')
                      InkWell(
                        onTap: () async {
                          DateTime localSel =
                              tempMonthDate ?? monthOptions.first;
                          final selected = await showDialog<DateTime>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Select Month'),
                              content: StatefulBuilder(
                                builder: (ctx, setInner) {
                                  return DropdownButton<DateTime>(
                                    value: localSel,
                                    isExpanded: true,
                                    items: monthOptions
                                        .map(
                                          (dt) => DropdownMenuItem(
                                            value: dt,
                                            child: Text(_formatMonthYear(dt)),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (dt) => setInner(
                                      () => localSel = dt ?? localSel,
                                    ),
                                  );
                                },
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton(
                                  onPressed: () => Navigator.pop(ctx, localSel),
                                  child: const Text('Select'),
                                ),
                              ],
                            ),
                          );
                          if (selected != null) {
                            setDialogState(() => tempMonthDate = selected);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12.0,
                            vertical: 8.0,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.primary,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_month,
                                size: 18,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Month: ${_formatMonthYear(tempMonthDate ?? monthOptions.first)}',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    const Text('Amount Range'),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: minAmountController,
                            decoration: const InputDecoration(hintText: 'Min'),
                            keyboardType: TextInputType.number,
                            onChanged: (val) {
                              final parsed = double.tryParse(val);
                              setDialogState(() {
                                if (parsed == null) {
                                  tempMinAmount = null;
                                } else {
                                  final clamped = parsed
                                      .clamp(minAvail, maxAvail)
                                      .toDouble();
                                  tempMinAmount = clamped;
                                  if (amountRange.start != clamped) {
                                    amountRange = RangeValues(
                                      clamped,
                                      amountRange.end < clamped
                                          ? clamped
                                          : amountRange.end,
                                    );
                                    final newMin = clamped.toStringAsFixed(0);
                                    if (minAmountController.text != newMin) {
                                      minAmountController.text = newMin;
                                    }
                                    if (amountRange.end < clamped) {
                                      final newMax = clamped.toStringAsFixed(0);
                                      if (maxAmountController.text != newMax) {
                                        maxAmountController.text = newMax;
                                      }
                                    }
                                  }
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: maxAmountController,
                            decoration: const InputDecoration(hintText: 'Max'),
                            keyboardType: TextInputType.number,
                            onChanged: (val) {
                              final parsed = double.tryParse(val);
                              setDialogState(() {
                                if (parsed == null) {
                                  tempMaxAmount = null;
                                } else {
                                  final clamped = parsed
                                      .clamp(minAvail, maxAvail)
                                      .toDouble();
                                  tempMaxAmount = clamped;
                                  if (amountRange.end != clamped) {
                                    amountRange = RangeValues(
                                      amountRange.start > clamped
                                          ? clamped
                                          : amountRange.start,
                                      clamped,
                                    );
                                    final newMax = clamped.toStringAsFixed(0);
                                    if (maxAmountController.text != newMax) {
                                      maxAmountController.text = newMax;
                                    }
                                    if (amountRange.start > clamped) {
                                      final newMin = clamped.toStringAsFixed(0);
                                      if (minAmountController.text != newMin) {
                                        minAmountController.text = newMin;
                                      }
                                    }
                                  }
                                }
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    RangeSlider(
                      values: amountRange,
                      min: minAvail,
                      max: maxAvail,
                      labels: RangeLabels(
                        amountRange.start.toStringAsFixed(0),
                        amountRange.end.toStringAsFixed(0),
                      ),
                      onChanged: (values) {
                        setDialogState(() {
                          amountRange = values;
                          tempMinAmount = values.start;
                          tempMaxAmount = values.end;
                          minAmountController.text = values.start
                              .toStringAsFixed(0);
                          maxAmountController.text = values.end.toStringAsFixed(
                            0,
                          );
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                child: const Text('Clear'),
                onPressed: () {
                  setDialogState(() {
                    tempCategory = null;
                    tempSingleDate = null;
                    tempStartDate = null;
                    tempEndDate = null;
                    tempMonthDate = null;
                    tempMinAmount = null;
                    tempMaxAmount = null;
                    tempHideDebt = false;
                    dateMode = 'none';
                    amountRange = RangeValues(minAvail, maxAvail);
                    minAmountController.text = minAvail.toStringAsFixed(0);
                    maxAmountController.text = maxAvail.toStringAsFixed(0);
                  });
                },
              ),
              ElevatedButton(
                child: const Text('Apply'),
                onPressed: () {
                  Navigator.of(context).pop({
                    'category': tempCategory,
                    'singleDate': tempSingleDate,
                    'startDate': tempStartDate,
                    'endDate': tempEndDate,
                    'monthDate': tempMonthDate,
                    'minAmount': tempMinAmount,
                    'maxAmount': tempMaxAmount,
                    'hideDebt': tempHideDebt,
                    'dateMode': dateMode,
                  });
                },
              ),
            ],
          ),
        );
      },
    );

    if (result != null) {
      if (!mounted) return;
      setState(() {
        _filterCategory = result['category'] as models.BudgetCategory?;
        final mode = (result['dateMode'] as String?) ?? 'none';
        if (mode == 'single') {
          _filterSingleDate = result['singleDate'] as DateTime?;
          _filterStartDate = null;
          _filterEndDate = null;
          _filterMonthDate = null;
        } else if (mode == 'range') {
          _filterStartDate = result['startDate'] as DateTime?;
          _filterEndDate = result['endDate'] as DateTime?;
          _filterSingleDate = null;
          _filterMonthDate = null;
        } else if (mode == 'month') {
          _filterMonthDate = result['monthDate'] as DateTime?;
          _filterSingleDate = null;
          _filterStartDate = null;
          _filterEndDate = null;
        } else {
          _filterSingleDate = null;
          _filterStartDate = null;
          _filterEndDate = null;
          _filterMonthDate = null;
        }
        _filterMinAmount = result['minAmount'] as double?;
        _filterMaxAmount = result['maxAmount'] as double?;
        final hideDebtRes = result['hideDebt'];
        if (hideDebtRes is bool) _hideDebt = hideDebtRes;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    try {
      return Consumer<AppState>(
        builder: (context, appState, child) {
          final filteredTxns = _getFilteredTransactions(appState);
          final filterCount = _activeFilterCount();

          return Scaffold(
            appBar: AppBar(
              title: const Text('Transactions'),
              actions: [
                ValueListenableBuilder<List<DetectedTransaction>>(
                  valueListenable:
                      NotificationCaptureService.instance.pendingTransactions,
                  builder: (context, pending, _) => IconButton(
                    tooltip: 'Auto-capture (TnG / Bank)',
                    icon: Badge(
                      isLabelVisible: pending.isNotEmpty,
                      label: Text('${pending.length}'),
                      child: const Icon(Icons.notifications_active_outlined),
                    ),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const NotificationCaptureScreen(),
                        ),
                      );
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Filter transactions',
                  icon: Badge(
                    isLabelVisible: filterCount > 0,
                    label: Text('$filterCount'),
                    child: const Icon(Icons.tune_rounded),
                  ),
                  onPressed: () => _showFilterDialog(appState),
                ),
                ...buildGlobalAppBarActions(context),
              ],
            ),
            floatingActionButton: appState.categories.isEmpty
                ? null
                : FloatingActionButton.extended(
                    onPressed: () => _showAddTransactionDialog(appState),
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
                  ),
            body: appState.isLoading
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CompactSectionHeader(
                          title: 'Activity',
                          subtitle:
                              '${filteredTxns.length} transaction${filteredTxns.length == 1 ? '' : 's'}${filterCount > 0 ? ' • $filterCount filter${filterCount == 1 ? '' : 's'} active' : ''}',
                          trailing: OutlinedButton.icon(
                            icon: const Icon(Icons.filter_list, size: 18),
                            label: Text(
                              filterCount > 0
                                  ? 'Filter ($filterCount)'
                                  : 'Filter',
                            ),
                            onPressed: () => _showFilterDialog(appState),
                          ),
                        ),
                        if (filterCount > 0) _buildActiveFilterChips(context),
                        ValueListenableBuilder<List<DetectedTransaction>>(
                          valueListenable: NotificationCaptureService
                              .instance
                              .pendingTransactions,
                          builder: (context, pending, _) {
                            if (pending.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            final latest = pending.first;
                            final count = pending.length;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: CompactStateBanner(
                                icon: Icons.notifications_active_rounded,
                                color: Theme.of(context).colorScheme.primary,
                                message: count == 1
                                    ? 'Detected ₹${latest.amount.toStringAsFixed(2)} (${latest.merchant.isNotEmpty ? latest.merchant : latest.sourceName})'
                                    : '$count detected TnG/bank payments waiting to record',
                                trailing: TextButton(
                                  onPressed: () {
                                    if (count == 1) {
                                      showRecordDetectedTransactionSheet(
                                        context,
                                        latest,
                                      );
                                    } else {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const NotificationCaptureScreen(),
                                        ),
                                      );
                                    }
                                  },
                                  child: Text(count == 1 ? 'Record' : 'Review'),
                                ),
                              ),
                            );
                          },
                        ),
                        Expanded(
                          child: appState.categories.isEmpty
                              ? const CompactEmptyState(
                                  icon: Icons.category_outlined,
                                  title: 'No categories available',
                                  message:
                                      'Create a budget category first, then record your transactions here.',
                                )
                              : filteredTxns.isEmpty
                              ? CompactEmptyState(
                                  icon: Icons.receipt_long_outlined,
                                  title: filterCount > 0
                                      ? 'No matching transactions'
                                      : 'No transactions yet',
                                  message: filterCount > 0
                                      ? 'Try clearing or adjusting your active filters.'
                                      : 'Tap Add below to record your first expense, payment, or contribution.',
                                  action: filterCount > 0
                                      ? OutlinedButton(
                                          onPressed: _clearAllFilters,
                                          child: const Text('Clear filters'),
                                        )
                                      : null,
                                )
                              : Scrollbar(
                                  controller: _txScroll,
                                  thumbVisibility: true,
                                  child: ListView(
                                    controller: _txScroll,
                                    padding: const EdgeInsets.only(bottom: 88),
                                    children: _buildGroupedTransactionWidgets(
                                      context,
                                      appState,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
          );
        },
      );
    } catch (e, st) {
      logError(e, st);
      return const Center(
        child: Text('An error occurred. Please restart the app.'),
      );
    }
  }
}
