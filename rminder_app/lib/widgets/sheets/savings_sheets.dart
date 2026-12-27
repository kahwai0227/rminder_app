import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../db/rminder_database.dart';
import '../../models/models.dart' as models;
import '../../providers/app_state.dart';
import '../../services/period_summary_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/currency_input_formatter.dart';
import '../../utils/formatters.dart';
import '../../utils/mutation_guard.dart';
import '../../utils/ui_intents.dart';
import '../compact_cards.dart';

enum _FundAction { contribute, spend, edit, delete }

/// Confirms and deletes a sinking fund along with its linked category & transactions.
Future<bool> confirmAndDeleteFund(
  BuildContext context,
  models.SinkingFund fund,
) async {
  final fundId = fund.id;
  if (fundId == null) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text('Delete "${fund.name}"?'),
      content: const Text(
        'This removes the fund, its linked budget category, and its transactions. This can\'t be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogCtx).colorScheme.error,
            foregroundColor: Theme.of(dialogCtx).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(dialogCtx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  final appState = Provider.of<AppState>(context, listen: false);
  return runGuardedMutation(
    context: context,
    failureMessage: 'Failed to delete fund.',
    action: () async {
      await RMinderDatabase.instance.deleteSinkingFundCascade(fundId);
      await appState.refresh();
      await appState.syncWidgetCategories();
      UiIntents.categoriesChangedEvent.value++;
    },
    onSuccess: () async {
      HapticFeedback.lightImpact();
      if (!context.mounted) return;
      showUndoSnackBar(context, message: 'Deleted "${fund.name}".');
    },
  );
}

/// Opens the compact action sheet when tapping a Savings row.
Future<void> showFundActionSheet(
  BuildContext context, {
  required models.SinkingFund fund,
  required SavingsFundSummary summary,
}) async {
  final action = await showModalBottomSheet<_FundAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetCtx) => _FundActionSheet(fund: fund, summary: summary),
  );

  if (action == null || !context.mounted) return;

  switch (action) {
    case _FundAction.contribute:
      await showContributeFundSheet(context, fund: fund, summary: summary);
      break;
    case _FundAction.spend:
      await showSpendFundSheet(context, fund: fund);
      break;
    case _FundAction.edit:
      await showFundFormSheet(context, existing: fund);
      break;
    case _FundAction.delete:
      await confirmAndDeleteFund(context, fund);
      break;
  }
}

/// Opens the Add / Edit Sinking Fund modal bottom sheet.
Future<void> showFundFormSheet(
  BuildContext context, {
  models.SinkingFund? existing,
}) async {
  final requestDelete = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetCtx) => _FundFormSheet(existing: existing),
  );

  if (requestDelete == true && existing != null && context.mounted) {
    await confirmAndDeleteFund(context, existing);
  }
}

/// Opens the Contribute to Fund sheet with 1-tap "Top up plan" chip and live ETA preview.
Future<void> showContributeFundSheet(
  BuildContext context, {
  required models.SinkingFund fund,
  required SavingsFundSummary summary,
}) async {
  final currencyCode = Provider.of<AppState>(
    context,
    listen: false,
  ).currencyCode;
  if (summary.remainingToTarget <= 0.005) {
    showUndoSnackBar(
      context,
      message:
          '"${fund.name}" already reached its ${AppFormatters.formatAmount(fund.targetAmount, currencyCode: currencyCode)} goal.',
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetCtx) => _ContributeFundSheet(fund: fund, summary: summary),
  );
}

/// Opens the Spend from Fund sheet with available balance readout and optional note.
Future<void> showSpendFundSheet(
  BuildContext context, {
  required models.SinkingFund fund,
}) async {
  if (fund.balance <= 0.005) {
    showUndoSnackBar(
      context,
      message: '"${fund.name}" has no available balance to spend.',
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetCtx) => _SpendFundSheet(fund: fund),
  );
}

// ============================================================================
// Sheet Implementations (All StatefulWidgets with proper dispose())
// ============================================================================

class _FundActionSheet extends StatelessWidget {
  final models.SinkingFund fund;
  final SavingsFundSummary summary;

  const _FundActionSheet({required this.fund, required this.summary});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );
    final goalReached = summary.remainingToTarget <= 0.005;
    final pct = (summary.progress * 100).round();

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CategoryIconBadge(
                  icon: goalReached
                      ? Icons.emoji_events_outlined
                      : Icons.savings_outlined,
                  color: goalReached ? fin.positive : fin.savings,
                  backgroundColor: goalReached
                      ? fin.positiveContainer
                      : fin.savingsContainer,
                  size: 38,
                  iconSize: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fund.name,
                        style: theme.textTheme.titleLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AppFormatters.formatAmount(fund.balance, currencyCode: currencyCode)} of ${AppFormatters.formatAmount(fund.targetAmount, currencyCode: currencyCode)} · $pct%',
                        style: tabularAmountStyle(compactMutedStyle(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit fund',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => Navigator.pop(context, _FundAction.edit),
                ),
                IconButton(
                  tooltip: 'Delete fund',
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: theme.colorScheme.error,
                  ),
                  onPressed: () => Navigator.pop(context, _FundAction.delete),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppProgressBar(
              value: summary.progress,
              height: 5,
              color: goalReached ? fin.positive : fin.savings,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('This Period', style: compactMutedStyle(context)),
                        const SizedBox(height: 2),
                        Text(
                          summary.monthlyPlan > 0.005
                              ? '${AppFormatters.formatAmount(summary.contributedThisPeriod, currencyCode: currencyCode)} / ${AppFormatters.formatAmount(summary.effectiveMonthlyPlan, currencyCode: currencyCode)}'
                              : AppFormatters.formatAmount(
                                  summary.contributedThisPeriod,
                                  currencyCode: currencyCode,
                                ),
                          style: tabularAmountStyle(
                            theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Goal ETA', style: compactMutedStyle(context)),
                      const SizedBox(height: 2),
                      Text(
                        goalReached
                            ? 'Goal reached ✓'
                            : (summary.estimatedMonthsToGoal != null
                                  ? AppFormatters.formatMonthsEta(
                                      summary.estimatedMonthsToGoal!,
                                    )
                                  : 'No monthly plan'),
                        style: tabularAmountStyle(
                          theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: goalReached
                                ? fin.positive
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(goalReached ? 'Goal Reached' : 'Contribute'),
                    onPressed: goalReached
                        ? null
                        : () => Navigator.pop(context, _FundAction.contribute),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.remove_rounded, size: 18),
                    label: const Text('Spend'),
                    onPressed: fund.balance <= 0.005
                        ? null
                        : () => Navigator.pop(context, _FundAction.spend),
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

class _FundFormSheet extends StatefulWidget {
  final models.SinkingFund? existing;

  const _FundFormSheet({this.existing});

  @override
  State<_FundFormSheet> createState() => _FundFormSheetState();
}

class _FundFormSheetState extends State<_FundFormSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _targetCtrl;
  late final TextEditingController _balanceCtrl;
  late final TextEditingController _monthlyCtrl;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final fund = widget.existing;
    _nameCtrl = TextEditingController(text: fund?.name ?? '');
    _targetCtrl = TextEditingController(
      text: (fund?.targetAmount ?? 0).toStringAsFixed(2),
    );
    _balanceCtrl = TextEditingController(
      text: (fund?.balance ?? 0).toStringAsFixed(2),
    );
    _monthlyCtrl = TextEditingController(
      text: (fund?.monthlyContribution ?? 0).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _balanceCtrl.dispose();
    _monthlyCtrl.dispose();
    super.dispose();
  }

  double _parseAmount(TextEditingController ctrl) {
    return double.tryParse(ctrl.text.trim().replaceAll(',', '')) ?? 0.0;
  }

  Future<void> _submit() async {
    if (_saving) return;
    final name = _nameCtrl.text.trim();
    final target = _parseAmount(_targetCtrl);
    final bal = _parseAmount(_balanceCtrl);
    final monthly = _parseAmount(_monthlyCtrl);

    if (name.isEmpty) {
      setState(() => _error = 'Enter a name for this savings fund.');
      return;
    }
    if (target <= 0) {
      setState(() => _error = 'Target amount must be greater than zero.');
      return;
    }
    if (bal < 0 || monthly < 0) {
      setState(() => _error = 'Amounts cannot be negative.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final appState = Provider.of<AppState>(context, listen: false);
    final clampedBal = bal > target ? target : bal;

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: _isEdit
          ? 'Failed to update fund.'
          : 'Failed to add fund.',
      action: () async {
        if (!_isEdit) {
          final catId = await RMinderDatabase.instance.ensureSavingsCategory(
            name,
            monthly: monthly,
          );
          await RMinderDatabase.instance.insertSinkingFund(
            models.SinkingFund(
              name: name,
              targetAmount: target,
              balance: clampedBal,
              monthlyContribution: monthly,
              budgetCategoryId: catId,
            ),
          );
        } else {
          final existing = widget.existing!;
          int? catId = existing.budgetCategoryId;
          catId ??= await RMinderDatabase.instance.ensureSavingsCategory(
            name,
            monthly: monthly,
          );
          await RMinderDatabase.instance.updateSinkingFund(
            existing.copyWith(
              name: name,
              targetAmount: target,
              balance: clampedBal,
              monthlyContribution: monthly,
              budgetCategoryId: catId,
            ),
          );
        }
        await appState.refresh();
        await appState.syncWidgetCategories();
        UiIntents.categoriesChangedEvent.value++;
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (mounted) {
          Navigator.pop(context, false);
        }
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
    final prefix = AppFormatters.inputPrefix(currencyCode);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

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
                    _isEdit ? 'Edit Fund' : 'New Savings Fund',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (_isEdit)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete'),
                    onPressed: _saving
                        ? null
                        : () => Navigator.pop(context, true),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              autofocus: !_isEdit,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Fund Name',
                hintText: 'e.g. Emergency Fund',
              ),
              maxLength: 20,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _targetCtrl,
              decoration: InputDecoration(
                labelText: 'Target Amount',
                prefixText: prefix,
              ),
              style: tabularAmountStyle(theme.textTheme.bodyLarge),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [CurrencyInputFormatter()],
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _balanceCtrl,
                    decoration: InputDecoration(
                      labelText: 'Current Balance',
                      prefixText: prefix,
                    ),
                    style: tabularAmountStyle(theme.textTheme.bodyLarge),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: false,
                      signed: false,
                    ),
                    inputFormatters: [CurrencyInputFormatter()],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _monthlyCtrl,
                    decoration: InputDecoration(
                      labelText: 'Monthly Plan',
                      prefixText: prefix,
                    ),
                    style: tabularAmountStyle(theme.textTheme.bodyLarge),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: false,
                      signed: false,
                    ),
                    inputFormatters: [CurrencyInputFormatter()],
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(_isEdit ? 'Save Changes' : 'Create Fund'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContributeFundSheet extends StatefulWidget {
  final models.SinkingFund fund;
  final SavingsFundSummary summary;

  const _ContributeFundSheet({required this.fund, required this.summary});

  @override
  State<_ContributeFundSheet> createState() => _ContributeFundSheetState();
}

class _ContributeFundSheetState extends State<_ContributeFundSheet> {
  late final TextEditingController _amountCtrl;
  bool _saving = false;
  String? _error;

  double get _remainingToTarget => widget.summary.remainingToTarget;
  double get _remainingPlan =>
      widget.summary.remainingPlanThisPeriod.clamp(0.0, _remainingToTarget);

  @override
  void initState() {
    super.initState();
    final initial = _remainingPlan > 0.005 ? _remainingPlan : 0.0;
    _amountCtrl = TextEditingController(text: initial.toStringAsFixed(2));
    _amountCtrl.addListener(_onAmountChanged);
  }

  @override
  void dispose() {
    _amountCtrl.removeListener(_onAmountChanged);
    _amountCtrl.dispose();
    super.dispose();
  }

  void _onAmountChanged() {
    if (!mounted) return;
    setState(() {
      if (_error != null) _error = null;
    });
  }

  double get _enteredAmount =>
      double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;

  void _setAmount(double value) {
    final text = value.clamp(0.0, _remainingToTarget).toStringAsFixed(2);
    _amountCtrl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _submit() async {
    if (_saving) return;
    final amt = _enteredAmount;
    final appState = Provider.of<AppState>(context, listen: false);
    final currencyCode = appState.currencyCode;

    if (amt <= 0.005) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (amt > _remainingToTarget + 0.005) {
      setState(
        () => _error =
            'Exceeds remaining target of ${AppFormatters.formatAmount(_remainingToTarget, currencyCode: currencyCode)}.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final actualAmt = amt > _remainingToTarget ? _remainingToTarget : amt;
    final newBalance = (widget.fund.balance + actualAmt).clamp(
      0.0,
      widget.fund.targetAmount,
    );
    final newPct = widget.fund.targetAmount > 0
        ? ((newBalance / widget.fund.targetAmount) * 100).round().clamp(0, 100)
        : 100;

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to contribute to fund.',
      action: () async {
        await RMinderDatabase.instance.contributeToFund(widget.fund, actualAmt);
        await appState.refresh();
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        Navigator.pop(context);
        final msg = (widget.fund.targetAmount - newBalance) <= 0.005
            ? 'Goal reached! ${widget.fund.name} is 100% funded'
            : 'Nice! +${AppFormatters.formatAmount(actualAmt, currencyCode: currencyCode)} to ${widget.fund.name} ($newPct% funded)';
        messenger?.clearSnackBars();
        messenger?.showSnackBar(
          SnackBar(
            content: Text(msg, maxLines: 2, overflow: TextOverflow.ellipsis),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );

    if (!ok && mounted) {
      setState(() => _saving = false);
    }
  }

  Widget _buildLivePreview(
    BuildContext context,
    String currencyCode,
    FinanceColors fin,
  ) {
    final theme = Theme.of(context);
    final amt = _enteredAmount;
    final isOverTarget = amt > _remainingToTarget + 0.005;

    if (isOverTarget) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: fin.warningContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Exceeds remaining target of ${AppFormatters.formatAmount(_remainingToTarget, currencyCode: currencyCode)}',
          style: tabularAmountStyle(
            theme.textTheme.bodySmall?.copyWith(
              color: fin.warning,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    final projectedBal = (widget.fund.balance + amt).clamp(
      0.0,
      widget.fund.targetAmount,
    );
    final prevPct = widget.fund.targetAmount > 0
        ? (widget.fund.balance / widget.fund.targetAmount)
        : 0.0;
    final nextPct = widget.fund.targetAmount > 0
        ? (projectedBal / widget.fund.targetAmount)
        : 0.0;
    final nextPctInt = (nextPct * 100).round().clamp(0, 100);
    final completesGoal =
        amt > 0.005 && (widget.fund.targetAmount - projectedBal) <= 0.005;

    String? milestoneCallout;
    if (completesGoal) {
      milestoneCallout = 'Completes goal! 🎉';
    } else if (amt > 0.005 && prevPct < 0.75 && nextPct >= 0.75) {
      milestoneCallout = 'Crosses 75% — Almost there!';
    } else if (amt > 0.005 && prevPct < 0.50 && nextPct >= 0.50) {
      milestoneCallout = 'Crosses Halfway milestone!';
    }

    final monthlyPlan = widget.fund.monthlyContribution;
    final currentMonths = widget.summary.estimatedMonthsToGoal;
    final newMonths = PeriodSummaryService.estimateMonthsToGoal(
      balance: projectedBal,
      target: widget.fund.targetAmount,
      monthlyContribution: monthlyPlan,
    );

    String etaLine;
    if (completesGoal) {
      etaLine = '100% funded after this contribution';
    } else if (monthlyPlan > 0.005 && newMonths != null) {
      final monthlyStr = AppFormatters.formatAmount(
        monthlyPlan,
        currencyCode: currencyCode,
        decimals: 0,
      );
      final etaStr = AppFormatters.formatMonthsEta(newMonths);
      final savedMonths = (currentMonths != null && newMonths < currentMonths)
          ? (currentMonths - newMonths)
          : 0;
      etaLine = savedMonths > 0
          ? 'At $monthlyStr/mo → $etaStr to goal ($savedMonths mo sooner)'
          : 'At $monthlyStr/mo → $etaStr to goal';
    } else {
      etaLine = 'After this: $nextPctInt% funded';
    }

    final isPositive = completesGoal || milestoneCallout != null;
    final bg = isPositive
        ? fin.positiveContainer
        : theme.colorScheme.surfaceContainer;
    final fg = isPositive ? fin.positive : theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                completesGoal
                    ? Icons.emoji_events_outlined
                    : Icons.trending_up_rounded,
                size: 16,
                color: fg,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  etaLine,
                  style: tabularAmountStyle(
                    theme.textTheme.bodySmall?.copyWith(
                      color: isPositive
                          ? fin.positive
                          : theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Text(
                '$nextPctInt%',
                style: tabularAmountStyle(
                  theme.textTheme.labelSmall?.copyWith(color: fg),
                ),
              ),
            ],
          ),
          if (milestoneCallout != null) ...[
            const SizedBox(height: 3),
            Text(
              milestoneCallout,
              style: theme.textTheme.labelSmall?.copyWith(color: fin.positive),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );
    final prefix = AppFormatters.inputPrefix(currencyCode);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final showTopUp = _remainingPlan > 0.005;
    final showFinish =
        _remainingToTarget > 0.005 &&
        (!showTopUp || (_remainingToTarget - _remainingPlan).abs() > 0.01);

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Contribute to ${widget.fund.name}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 3),
            Text(
              '${AppFormatters.formatAmount(_remainingToTarget, currencyCode: currencyCode)} left to reach goal',
              style: tabularAmountStyle(compactMutedStyle(context)),
            ),
            if (showTopUp || showFinish) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (showTopUp)
                    ActionChip(
                      avatar: Icon(
                        Icons.bolt_rounded,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(
                        'Top up plan (${AppFormatters.formatAmount(_remainingPlan, currencyCode: currencyCode)})',
                        style: tabularAmountStyle(theme.textTheme.labelMedium),
                      ),
                      onPressed: () => _setAmount(_remainingPlan),
                    ),
                  if (showFinish)
                    ActionChip(
                      label: Text(
                        'Finish goal (${AppFormatters.formatAmount(_remainingToTarget, currencyCode: currencyCode)})',
                        style: tabularAmountStyle(theme.textTheme.labelMedium),
                      ),
                      onPressed: () => _setAmount(_remainingToTarget),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Contribution Amount',
                prefixText: prefix,
              ),
              style: tabularAmountStyle(
                theme.textTheme.headlineSmall?.copyWith(fontSize: 22),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [CurrencyInputFormatter()],
            ),
            const SizedBox(height: 10),
            _buildLivePreview(context, currencyCode, fin),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: const Text('Confirm Contribution'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpendFundSheet extends StatefulWidget {
  final models.SinkingFund fund;

  const _SpendFundSheet({required this.fund});

  @override
  State<_SpendFundSheet> createState() => _SpendFundSheetState();
}

class _SpendFundSheetState extends State<_SpendFundSheet> {
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(text: '0.00');
    _noteCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final amt =
        double.tryParse(_amountCtrl.text.trim().replaceAll(',', '')) ?? 0.0;
    final appState = Provider.of<AppState>(context, listen: false);
    final currencyCode = appState.currencyCode;

    if (amt <= 0.005) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (amt > widget.fund.balance + 0.005) {
      setState(
        () => _error =
            'Amount exceeds available balance of ${AppFormatters.formatAmount(widget.fund.balance, currencyCode: currencyCode)}.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final note = _noteCtrl.text.trim();
    final remainingBal = (widget.fund.balance - amt).clamp(
      0.0,
      double.infinity,
    );

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to spend from fund.',
      action: () async {
        await RMinderDatabase.instance.spendFromFund(
          widget.fund,
          amt,
          note: note.isEmpty ? null : note,
        );
        await appState.refresh();
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        Navigator.pop(context);
        messenger?.clearSnackBars();
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Spent ${AppFormatters.formatAmount(amt, currencyCode: currencyCode)} from ${widget.fund.name} · ${AppFormatters.formatAmount(remainingBal, currencyCode: currencyCode)} left',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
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
    final prefix = AppFormatters.inputPrefix(currencyCode);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Spend from ${widget.fund.name}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 3),
            Text(
              'Available balance: ${AppFormatters.formatAmount(widget.fund.balance, currencyCode: currencyCode)}',
              style: tabularAmountStyle(compactMutedStyle(context)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Amount to Spend',
                prefixText: prefix,
              ),
              style: tabularAmountStyle(
                theme.textTheme.headlineSmall?.copyWith(fontSize: 22),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [CurrencyInputFormatter()],
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Flight booking',
              ),
              maxLength: 40,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: const Text('Confirm Withdrawal'),
            ),
          ],
        ),
      ),
    );
  }
}
