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

enum _LiabilityAction { pay, edit, delete }

/// Confirms and deletes a liability along with its linked category & transactions.
Future<bool> confirmAndDeleteLiability(
  BuildContext context,
  models.Liability liability,
) async {
  final liabId = liability.id;
  if (liabId == null) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text('Delete "${liability.name}"?'),
      content: const Text(
        'This removes the liability, its linked budget category, and its transactions. This can\'t be undone.',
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
    failureMessage: 'Failed to delete liability.',
    action: () async {
      await RMinderDatabase.instance.deleteLiabilityCascade(liabId);
      await appState.refresh();
      await appState.syncWidgetCategories();
      UiIntents.categoriesChangedEvent.value++;
    },
    onSuccess: () async {
      HapticFeedback.lightImpact();
      if (!context.mounted) return;
      showUndoSnackBar(context, message: 'Deleted "${liability.name}".');
    },
  );
}

/// Opens the compact action sheet when tapping a Liability row.
Future<void> showLiabilityActionSheet(
  BuildContext context, {
  required models.Liability liability,
  required DebtItemSummary summary,
}) async {
  final action = await showModalBottomSheet<_LiabilityAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetCtx) =>
        _LiabilityActionSheet(liability: liability, summary: summary),
  );

  if (action == null || !context.mounted) return;

  switch (action) {
    case _LiabilityAction.pay:
      await showPayLiabilitySheet(
        context,
        liability: liability,
        summary: summary,
      );
      break;
    case _LiabilityAction.edit:
      await showLiabilityFormSheet(context, existing: liability);
      break;
    case _LiabilityAction.delete:
      await confirmAndDeleteLiability(context, liability);
      break;
  }
}

/// Opens the Add / Edit Liability modal bottom sheet.
Future<void> showLiabilityFormSheet(
  BuildContext context, {
  models.Liability? existing,
}) async {
  final requestDelete = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetCtx) => _LiabilityFormSheet(existing: existing),
  );

  if (requestDelete == true && existing != null && context.mounted) {
    await confirmAndDeleteLiability(context, existing);
  }
}

/// Opens the Pay / Extra Payment sheet with live months-shaved payoff preview.
Future<void> showPayLiabilitySheet(
  BuildContext context, {
  required models.Liability liability,
  required DebtItemSummary summary,
}) async {
  if (liability.balance <= 0.005) {
    showUndoSnackBar(
      context,
      message: '"${liability.name}" is already paid off.',
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetCtx) =>
        _PayLiabilitySheet(liability: liability, summary: summary),
  );
}

// ============================================================================
// Sheet Implementations (All StatefulWidgets with proper dispose())
// ============================================================================

class _LiabilityActionSheet extends StatelessWidget {
  final models.Liability liability;
  final DebtItemSummary summary;

  const _LiabilityActionSheet({required this.liability, required this.summary});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final currencyCode = context.select<AppState, String>(
      (s) => s.currencyCode,
    );

    final hasMinimum = summary.plannedMin > 0.005;
    final minAlreadyMet = hasMinimum && summary.remainingMin <= 0.005;
    final isPaidOff = liability.balance <= 0.005;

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
                  icon: Icons.credit_card_outlined,
                  color: minAlreadyMet ? fin.positive : fin.debt,
                  backgroundColor: minAlreadyMet
                      ? fin.positiveContainer
                      : fin.debtContainer,
                  size: 38,
                  iconSize: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              liability.name,
                              style: theme.textTheme.titleLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (summary.isSnowballFocus) ...[
                            const SizedBox(width: 6),
                            StatusPill(
                              label: 'Focus',
                              color: fin.debt,
                              backgroundColor: fin.debtContainer,
                              icon: Icons.bolt_rounded,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AppFormatters.formatAmount(liability.balance, currencyCode: currencyCode)} balance left',
                        style: tabularAmountStyle(compactMutedStyle(context)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit liability',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () =>
                      Navigator.pop(context, _LiabilityAction.edit),
                ),
                IconButton(
                  tooltip: 'Delete liability',
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: theme.colorScheme.error,
                  ),
                  onPressed: () =>
                      Navigator.pop(context, _LiabilityAction.delete),
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppProgressBar(
              value: summary.minProgress,
              height: 5,
              color: minAlreadyMet ? fin.positive : fin.debt,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'This Period',
                              style: compactMutedStyle(context),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              hasMinimum
                                  ? '${AppFormatters.formatAmount(summary.paidThisPeriod, currencyCode: currencyCode)} / ${AppFormatters.formatAmount(summary.plannedMin, currencyCode: currencyCode)}'
                                  : '${AppFormatters.formatAmount(summary.paidThisPeriod, currencyCode: currencyCode)} (No min)',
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
                          Text(
                            'Payoff Est.',
                            style: compactMutedStyle(context),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isPaidOff
                                ? 'Paid off ✓'
                                : (summary.estimatedMonthsToPayoff != null
                                      ? AppFormatters.formatMonthsEta(
                                          summary.estimatedMonthsToPayoff!,
                                        )
                                      : 'No min set'),
                            style: tabularAmountStyle(
                              theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isPaidOff
                                    ? fin.positive
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (summary.totalPaidEver > 0.005) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${(summary.lifetimeProgress * 100).round()}% paid off · ${AppFormatters.formatAmount(summary.totalPaidEver, currencyCode: currencyCode)} paid lifetime (excl. interest)',
                      style: tabularAmountStyle(compactMutedStyle(context)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              icon: Icon(
                isPaidOff
                    ? Icons.check_circle_outline
                    : (minAlreadyMet
                          ? Icons.bolt_rounded
                          : Icons.payment_rounded),
                size: 18,
              ),
              label: Text(
                isPaidOff
                    ? 'Paid Off'
                    : (minAlreadyMet ? 'Make Extra Payment' : 'Make Payment'),
              ),
              onPressed: isPaidOff
                  ? null
                  : () => Navigator.pop(context, _LiabilityAction.pay),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiabilityFormSheet extends StatefulWidget {
  final models.Liability? existing;

  const _LiabilityFormSheet({this.existing});

  @override
  State<_LiabilityFormSheet> createState() => _LiabilityFormSheetState();
}

class _LiabilityFormSheetState extends State<_LiabilityFormSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _balanceCtrl;
  late final TextEditingController _plannedCtrl;
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final liab = widget.existing;
    _nameCtrl = TextEditingController(text: liab?.name ?? '');
    _balanceCtrl = TextEditingController(
      text: (liab?.balance ?? 0).toStringAsFixed(2),
    );
    _plannedCtrl = TextEditingController(
      text: (liab?.planned ?? 0).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    _plannedCtrl.dispose();
    super.dispose();
  }

  double _parseAmount(TextEditingController ctrl) {
    return double.tryParse(ctrl.text.trim().replaceAll(',', '')) ?? 0.0;
  }

  Future<void> _submit() async {
    if (_saving) return;
    final name = _nameCtrl.text.trim();
    final balance = _parseAmount(_balanceCtrl);
    final planned = _parseAmount(_plannedCtrl);

    if (name.isEmpty) {
      setState(() => _error = 'Enter a name for this liability.');
      return;
    }
    if (balance < 0 || planned < 0) {
      setState(() => _error = 'Amounts cannot be negative.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final appState = Provider.of<AppState>(context, listen: false);

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: _isEdit
          ? 'Failed to update liability.'
          : 'Failed to add liability.',
      action: () async {
        if (!_isEdit) {
          final catId = await RMinderDatabase.instance.ensureDebtCategory(
            name,
            planned: planned,
          );
          await RMinderDatabase.instance.insertLiability(
            models.Liability(
              name: name,
              balance: balance,
              planned: planned,
              budgetCategoryId: catId,
            ),
          );
        } else {
          final existing = widget.existing!;
          int catId = existing.budgetCategoryId;
          if (catId <= 0) {
            catId = await RMinderDatabase.instance.ensureDebtCategory(
              name,
              planned: planned,
            );
          }
          await RMinderDatabase.instance.updateLiability(
            existing.copyWith(
              name: name,
              balance: balance,
              planned: planned,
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
                    _isEdit ? 'Edit Liability' : 'New Liability',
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
                labelText: 'Liability Name',
                hintText: 'e.g. Car Loan, PTPTN, Credit Card',
              ),
              maxLength: 20,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 8),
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
                    controller: _plannedCtrl,
                    decoration: InputDecoration(
                      labelText: 'Monthly Min',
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
              child: Text(_isEdit ? 'Save Changes' : 'Add Liability'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PayLiabilitySheet extends StatefulWidget {
  final models.Liability liability;
  final DebtItemSummary summary;

  const _PayLiabilitySheet({required this.liability, required this.summary});

  @override
  State<_PayLiabilitySheet> createState() => _PayLiabilitySheetState();
}

class _PayLiabilitySheetState extends State<_PayLiabilitySheet> {
  late final TextEditingController _amountCtrl;
  bool _saving = false;
  String? _error;

  bool get _hasMinimum => widget.summary.plannedMin > 0.005;
  double get _remainingMin => widget.summary.remainingMin;
  bool get _minAlreadyMet => _hasMinimum && _remainingMin <= 0.005;

  @override
  void initState() {
    super.initState();
    double initial = 0.0;
    if (_hasMinimum && _remainingMin > 0.005) {
      initial =
          widget.liability.balance > 0.005 &&
              widget.liability.balance < _remainingMin
          ? widget.liability.balance
          : _remainingMin;
    }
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

  double _computeExtraPortion(double amt) {
    if (!_hasMinimum || amt <= 0.005) return 0.0;
    if (_minAlreadyMet) return amt;
    final afterPaid = widget.summary.paidThisPeriod + amt;
    return afterPaid > widget.summary.plannedMin
        ? (afterPaid - widget.summary.plannedMin)
        : 0.0;
  }

  void _setAmount(double value) {
    final text = value.clamp(0.0, double.infinity).toStringAsFixed(2);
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
    final remainingBalance = widget.liability.balance;

    if (amt <= 0.005) {
      setState(() => _error = 'Enter a payment amount greater than zero.');
      return;
    }
    if (remainingBalance <= 0.005) {
      setState(() => _error = 'This liability is already paid off.');
      return;
    }
    if (amt > remainingBalance + 0.005) {
      setState(
        () => _error =
            'Exceeds remaining balance of ${AppFormatters.formatAmount(remainingBalance, currencyCode: currencyCode)}.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final actualAmt = amt > remainingBalance ? remainingBalance : amt;
    final extraToRecord = _computeExtraPortion(actualAmt);
    final paidOffNow = actualAmt >= remainingBalance - 0.005;
    final meetsMinNow =
        _hasMinimum &&
        !_minAlreadyMet &&
        (widget.summary.paidThisPeriod + actualAmt) >=
            widget.summary.plannedMin - 0.005;

    final ok = await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to record payment.',
      action: () async {
        final txId = await RMinderDatabase.instance.payLiability(
          widget.liability,
          actualAmt,
        );
        if (extraToRecord > 0.005 && widget.liability.id != null) {
          await RMinderDatabase.instance.insertExtraPayment(
            liabilityId: widget.liability.id!,
            amount: extraToRecord,
            date: DateTime.now(),
            transactionId: txId,
          );
        }
        await appState.refresh();
      },
      onSuccess: () async {
        HapticFeedback.lightImpact();
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        Navigator.pop(context);
        final String msg;
        if (paidOffNow) {
          msg = 'Paid off ${widget.liability.name}! 🎉';
        } else if (extraToRecord > 0.005) {
          msg =
              'Great boost! +${AppFormatters.formatAmount(extraToRecord, currencyCode: currencyCode)} extra on ${widget.liability.name}';
        } else if (meetsMinNow) {
          msg = 'Minimum met for ${widget.liability.name} ✓';
        } else {
          msg =
              'Logged ${AppFormatters.formatAmount(actualAmt, currencyCode: currencyCode)} payment on ${widget.liability.name}';
        }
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

  Widget _buildPayoffPreview(
    BuildContext context,
    String currencyCode,
    FinanceColors fin,
  ) {
    final theme = Theme.of(context);
    final amt = _enteredAmount;
    if (amt <= 0.005) {
      return const SizedBox.shrink();
    }

    final balance = widget.liability.balance;
    if (amt > balance + 0.005) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: fin.warningContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Exceeds remaining balance of ${AppFormatters.formatAmount(balance, currencyCode: currencyCode)}',
          style: tabularAmountStyle(
            theme.textTheme.bodySmall?.copyWith(
              color: fin.warning,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    final newBalance = (balance - amt).clamp(0.0, double.infinity);
    final paysOffCompletely = balance > 0.005 && amt >= balance - 0.005;
    final extraOverMin = _computeExtraPortion(amt);

    if (paysOffCompletely) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: fin.positiveContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(Icons.celebration_outlined, size: 16, color: fin.positive),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pays off ${widget.liability.name} completely! 🎉',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: fin.positive,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_hasMinimum && extraOverMin > 0.005) {
      final monthsShaved =
          PeriodSummaryService.estimateMonthsShavedByExtraPayment(
            balance: balance,
            monthlyMin: widget.summary.plannedMin,
            extraAmount: extraOverMin,
          );
      final extraStr = AppFormatters.formatAmount(
        extraOverMin,
        currencyCode: currencyCode,
        decimals: 0,
      );
      final previewText = monthsShaved >= 1
          ? 'Extra $extraStr shaves ~$monthsShaved mo off payoff (excl. interest)'
          : 'Extra $extraStr applied · New balance: ${AppFormatters.formatAmount(newBalance, currencyCode: currencyCode)}';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: fin.positiveContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(Icons.bolt_rounded, size: 16, color: fin.positive),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                previewText,
                style: tabularAmountStyle(
                  theme.textTheme.bodySmall?.copyWith(
                    color: fin.positive,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'New balance: ${AppFormatters.formatAmount(newBalance, currencyCode: currencyCode)}',
        style: tabularAmountStyle(
          theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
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

    final effectiveRemMin =
        widget.liability.balance > 0.005 &&
            widget.liability.balance < _remainingMin
        ? widget.liability.balance
        : _remainingMin;
    final showRemMinChip =
        _hasMinimum &&
        effectiveRemMin > 0.005 &&
        (widget.liability.balance - effectiveRemMin).abs() > 0.01;
    final showPayOffChip = widget.liability.balance > 0.005;

    final subtitle = _hasMinimum
        ? (_minAlreadyMet
              ? 'Minimum met this period ✓ · Balance ${AppFormatters.formatAmount(widget.liability.balance, currencyCode: currencyCode)}'
              : 'Remaining min: ${AppFormatters.formatAmount(_remainingMin, currencyCode: currencyCode)} · Balance ${AppFormatters.formatAmount(widget.liability.balance, currencyCode: currencyCode)}')
        : 'No monthly min · Balance ${AppFormatters.formatAmount(widget.liability.balance, currencyCode: currencyCode)}';

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _minAlreadyMet
                  ? 'Extra Payment · ${widget.liability.name}'
                  : 'Pay ${widget.liability.name}',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: tabularAmountStyle(compactMutedStyle(context)),
            ),
            if (showRemMinChip || showPayOffChip) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (showRemMinChip)
                    ActionChip(
                      label: Text(
                        'Min due (${AppFormatters.formatAmount(effectiveRemMin, currencyCode: currencyCode)})',
                        style: tabularAmountStyle(theme.textTheme.labelMedium),
                      ),
                      onPressed: () => _setAmount(effectiveRemMin),
                    ),
                  if (showPayOffChip)
                    ActionChip(
                      avatar: Icon(
                        Icons.check_circle_outline,
                        size: 16,
                        color: fin.positive,
                      ),
                      label: Text(
                        'Pay off (${AppFormatters.formatAmount(widget.liability.balance, currencyCode: currencyCode)})',
                        style: tabularAmountStyle(theme.textTheme.labelMedium),
                      ),
                      onPressed: () => _setAmount(widget.liability.balance),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: _minAlreadyMet ? 'Extra Amount' : 'Amount to Pay',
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
            if (_enteredAmount > 0.005) ...[
              const SizedBox(height: 10),
              _buildPayoffPreview(context, currencyCode, fin),
            ],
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
              child: Text(
                _minAlreadyMet ? 'Confirm Extra Payment' : 'Confirm Payment',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
