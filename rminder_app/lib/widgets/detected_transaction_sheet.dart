import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../db/rminder_database.dart';
import '../models/models.dart' as models;
import '../providers/app_state.dart';
import '../services/notification_capture_service.dart';
import '../services/transaction_notification_parser.dart';
import '../theme/app_theme.dart';
import '../utils/currency_input_formatter.dart';
import '../utils/mutation_guard.dart';
import 'compact_cards.dart';

/// Opens a pre-filled modal bottom sheet to review and save a detected TnG / bank transaction.
/// Returns `true` if the transaction was saved, `false` if dismissed/cancelled.
Future<bool> showRecordDetectedTransactionSheet(
  BuildContext context,
  DetectedTransaction detected,
) async {
  final appState = Provider.of<AppState>(context, listen: false);
  if (appState.categories.isEmpty && !appState.isLoading) {
    await appState.loadAllData();
  }
  final suggestedCategoryId = await NotificationCaptureService.instance
      .getSuggestedCategoryId(detected);
  if (!context.mounted) return false;

  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _DetectedTransactionSheet(
      detected: detected,
      suggestedCategoryId: suggestedCategoryId,
    ),
  );
  return result ?? false;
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
  models.BudgetCategory? _selectedCategory;
  bool _wasAutoSuggested = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.detected.amount.toStringAsFixed(2),
    );
    _noteCtrl = TextEditingController(text: widget.detected.suggestedNote);
    _selectedDate = widget.detected.timestamp;

    final state = Provider.of<AppState>(context, listen: false);
    if (state.categories.isNotEmpty) {
      if (widget.suggestedCategoryId != null) {
        final match = state.categories.where(
          (c) => c.id == widget.suggestedCategoryId,
        );
        if (match.isNotEmpty) {
          _selectedCategory = match.first;
          _wasAutoSuggested = true;
        }
      }
      if (_selectedCategory == null) {
        // Prefer an active expense category over debt/savings as the default pick
        final debtIds = state.liabilities
            .map((l) => l.budgetCategoryId)
            .toSet();
        final fundIds = state.sinkingFunds
            .where((f) => f.budgetCategoryId != null)
            .map((f) => f.budgetCategoryId!)
            .toSet();
        final regularExpenses = state.categories.where(
          (c) =>
              c.inBudget &&
              c.id != null &&
              !debtIds.contains(c.id!) &&
              !fundIds.contains(c.id!),
        );
        _selectedCategory = regularExpenses.isNotEmpty
            ? regularExpenses.first
            : state.categories.first;
      }
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) {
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
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  Future<void> _save(AppState appState) async {
    final amount =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
    final catId = _selectedCategory?.id;
    if (catId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category.')),
      );
      return;
    }
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Amount must be greater than 0.')),
      );
      return;
    }

    await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to save detected transaction.',
      action: () async {
        await RMinderDatabase.instance.insertTransaction(
          models.Transaction(
            categoryId: catId,
            amount: amount,
            date: _selectedDate,
            note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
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
        await appState.refresh();
        if (!mounted) return;
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Recorded ₹${amount.toStringAsFixed(2)} in ${_selectedCategory!.name}.',
            ),
          ),
        );
      },
    );
  }

  Future<void> _dismiss() async {
    await NotificationCaptureService.instance.dismissPending(
      widget.detected.id,
    );
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final appState = Provider.of<AppState>(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CategoryIconBadge(
                  icon: Icons.notifications_active_outlined,
                  color: theme.colorScheme.primary,
                  size: 42,
                  iconSize: 21,
                ),
                const SizedBox(width: 12),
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
                              label: 'Category remembered',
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
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.6,
                    ),
                  ),
                ),
                child: Text(
                  widget.detected.rawText,
                  style: compactMutedStyle(context),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (appState.categories.isEmpty)
              const CompactStateBanner(
                message:
                    'No categories found yet. Create a budget category in the Budget tab first.',
                icon: Icons.category_outlined,
              )
            else ...[
              DropdownButtonFormField<models.BudgetCategory>(
                initialValue: _selectedCategory,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: appState.categories
                    .map(
                      (cat) => DropdownMenuItem(
                        value: cat,
                        child: Text(cat.name),
                      ),
                    )
                    .toList(),
                onChanged: (cat) => setState(() {
                  _selectedCategory = cat;
                  _wasAutoSuggested = false;
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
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
                controller: _noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Merchant / Note (optional)',
                ),
                maxLength: 30,
              ),
              const SizedBox(height: 4),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) {
                    setState(() => _selectedDate = picked);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Date: ${_formatDate(_selectedDate)}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _dismiss,
                    child: const Text('Ignore'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Save Transaction'),
                    onPressed: appState.categories.isEmpty
                        ? null
                        : () => _save(appState),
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
