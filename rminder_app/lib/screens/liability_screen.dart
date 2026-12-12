import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../db/rminder_database.dart';
import '../models/models.dart' as models;
import '../utils/logger.dart';
import '../utils/ui_intents.dart';
import '../utils/currency_input_formatter.dart';
import '../utils/mutation_guard.dart';
import '../theme/app_theme.dart';
import '../widgets/compact_cards.dart';
import '../main.dart' show buildGlobalAppBarActions;
import '../main.dart' as app;

class LiabilitiesPage extends StatefulWidget {
  const LiabilitiesPage({super.key});
  @override
  State<LiabilitiesPage> createState() => _LiabilitiesPageState();
}

class _LiabilitiesPageState extends State<LiabilitiesPage> {
  bool _dialogOpenGuard = false;
  final ScrollController _liabScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Provider.of<AppState>(context, listen: false).loadAllData();
    });
    UiIntents.editLiabilityId.addListener(_maybeOpenEditFromIntent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (UiIntents.editLiabilityId.value != null) {
        _maybeOpenEditFromIntent();
      }
    });
  }

  @override
  void dispose() {
    UiIntents.editLiabilityId.removeListener(_maybeOpenEditFromIntent);
    _liabScroll.dispose();
    super.dispose();
  }

  void _maybeOpenEditFromIntent() {
    final id = UiIntents.editLiabilityId.value;
    if (id == null) return;
    final idx = Provider.of<AppState>(
      context,
      listen: false,
    ).liabilities.indexWhere((l) => l.id == id);
    if (idx == -1) {
      return;
    }
    if (mounted && !_dialogOpenGuard) {
      UiIntents.editLiabilityId.value = null;
      _dialogOpenGuard = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        _addOrEditLiability(
          Provider.of<AppState>(context, listen: false).liabilities,
          index: idx,
        );
        await Future.delayed(const Duration(milliseconds: 300));
        if (mounted) _dialogOpenGuard = false;
      });
    }
  }

  Future<void> _loadLiabilities() async {
    try {
      await Provider.of<AppState>(context, listen: false).loadAllData();
      _maybeOpenEditFromIntent();
    } catch (e, st) {
      logError(e, st);
    }
  }

  void _addOrEditLiability(
    List<models.Liability> liabilitiesList, {
    int? index,
  }) {
    final nameController = TextEditingController(
      text: index != null ? liabilitiesList[index].name : '',
    );
    final balanceController = TextEditingController(
      text: index != null
          ? liabilitiesList[index].balance.toStringAsFixed(2)
          : '0.00',
    );
    final plannedController = TextEditingController(
      text: index != null
          ? liabilitiesList[index].planned.toStringAsFixed(2)
          : '0.00',
    );
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(index == null ? 'Add Liability' : 'Edit Liability'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatefulBuilder(
              builder: (context, setState) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Liability Name',
                      ),
                      maxLength: 20,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: balanceController,
                      decoration: const InputDecoration(
                        labelText: 'Current Balance',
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
                      controller: plannedController,
                      decoration: const InputDecoration(
                        labelText: 'Minimum Payment',
                        prefixText: '₹ ',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: false,
                        signed: false,
                      ),
                      inputFormatters: [CurrencyInputFormatter()],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameController.text.trim();
              final balance =
                  double.tryParse(
                    balanceController.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              final planned =
                  double.tryParse(
                    plannedController.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              if (name.isEmpty || balance < 0 || planned < 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter valid values.')),
                );
                return;
              }
              await runGuardedMutation(
                context: context,
                failureMessage: index == null
                    ? 'Failed to add liability.'
                    : 'Failed to update liability.',
                action: () async {
                  if (index == null) {
                    final catId = await RMinderDatabase.instance
                        .ensureDebtCategory(name, planned: planned);
                    await RMinderDatabase.instance.insertLiability(
                      models.Liability(
                        name: name,
                        balance: balance,
                        planned: planned,
                        budgetCategoryId: catId,
                      ),
                    );
                  } else {
                    final liab = liabilitiesList[index];
                    int catId = liab.budgetCategoryId;
                    // Ensure category exists if missing (legacy)
                    if (catId <= 0) {
                      catId = await RMinderDatabase.instance.ensureDebtCategory(
                        name,
                        planned: planned,
                      );
                    }
                    await RMinderDatabase.instance.updateLiability(
                      models.Liability(
                        id: liab.id,
                        name: name,
                        balance: balance,
                        planned: planned,
                        budgetCategoryId: catId,
                      ),
                    );
                  }
                  await _loadLiabilities();
                  await app.syncWidgetCategories();
                  UiIntents.categoriesChangedEvent.value++;
                },
                onSuccess: () async {
                  if (context.mounted) Navigator.of(context).pop();
                },
              );
            },
            child: Text(index == null ? 'Add' : 'Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _removeLiability(
    List<models.Liability> liabilitiesList,
    int index,
  ) async {
    final liab = liabilitiesList[index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Liability'),
        content: Text(
          'Deleting "${liab.name}" will also delete its linked budget category and all its transactions. This action cannot be undone. Continue?',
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
    if (confirmed != true || !mounted) return;

    await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to delete liability.',
      action: () async {
        await RMinderDatabase.instance.deleteLiabilityCascade(liab.id!);
        await _loadLiabilities();
        await app.syncWidgetCategories();
        UiIntents.categoriesChangedEvent.value++;
      },
      onSuccess: () async {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Liability "${liab.name}" and related data deleted.'),
          ),
        );
      },
    );
  }

  Future<void> _openPaymentDialog(
    models.Liability liab,
    double paid,
  ) async {
    final hasMinimum = liab.planned > 0.005;
    final remaining = (liab.planned - paid).clamp(0.0, double.infinity);
    if (!hasMinimum || remaining > 0.005) {
      final controller = TextEditingController(
        text: remaining.toStringAsFixed(2),
      );
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('Pay ${liab.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasMinimum) ...[
                Text(
                  'Remaining minimum this period: ₹${remaining.toStringAsFixed(2)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Amount to pay',
                  prefixText: '₹ ',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: false,
                  signed: false,
                ),
                inputFormatters: [CurrencyInputFormatter()],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final amt =
                    double.tryParse(
                      controller.text.trim().replaceAll(',', ''),
                    ) ??
                    0;
                if (amt <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enter a valid amount.')),
                  );
                  return;
                }
                await runGuardedMutation(
                  context: context,
                  failureMessage: 'Failed to record payment.',
                  action: () async {
                    final txId = await RMinderDatabase.instance.payLiability(
                      liab,
                      amt,
                    );
                    final afterPaid = paid + amt;
                    final extra = afterPaid > liab.planned
                        ? (afterPaid - liab.planned)
                        : 0.0;
                    if (extra > 0) {
                      await RMinderDatabase.instance.insertExtraPayment(
                        liabilityId: liab.id!,
                        amount: extra,
                        date: DateTime.now(),
                        transactionId: txId,
                      );
                    }
                    await _loadLiabilities();
                  },
                  onSuccess: () async {
                    if (context.mounted) Navigator.pop(context);
                  },
                );
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
    } else {
      final controller = TextEditingController(text: '0.00');
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('Extra payment - ${liab.name}'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Extra amount',
              prefixText: '₹ ',
            ),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: false,
              signed: false,
            ),
            inputFormatters: [CurrencyInputFormatter()],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final extra =
                    double.tryParse(
                      controller.text.trim().replaceAll(',', ''),
                    ) ??
                    0;
                if (extra <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enter a valid amount.')),
                  );
                  return;
                }
                await runGuardedMutation(
                  context: context,
                  failureMessage: 'Failed to record extra payment.',
                  action: () async {
                    final txId = await RMinderDatabase.instance.payLiability(
                      liab,
                      extra,
                    );
                    await RMinderDatabase.instance.insertExtraPayment(
                      liabilityId: liab.id!,
                      amount: extra,
                      date: DateTime.now(),
                      transactionId: txId,
                    );
                    await _loadLiabilities();
                  },
                  onSuccess: () async {
                    if (context.mounted) Navigator.pop(context);
                  },
                );
              },
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final liabilitiesList = appState.liabilities;
    final paidThisMonth = appState.paidLiabilitiesThisMonth;
    final theme = Theme.of(context);
    final fin = context.financeColors;

    final totalDebt = liabilitiesList.fold<double>(
      0.0,
      (s, l) => s + l.balance,
    );
    final totalMin = liabilitiesList.fold<double>(0.0, (s, l) => s + l.planned);
    final totalPaid = liabilitiesList.fold<double>(
      0.0,
      (s, l) => s + (paidThisMonth[l.id ?? -1] ?? 0.0),
    );
    final minProgress = totalMin <= 0
        ? (totalPaid > 0 ? 1.0 : 0.0)
        : (totalPaid / totalMin).clamp(0.0, 1.0);
    final minPct = (minProgress * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Liabilities'),
        actions: buildGlobalAppBarActions(context),
      ),
      body: Scrollbar(
        controller: _liabScroll,
        thumbVisibility: true,
        child: ListView(
          controller: _liabScroll,
          padding: kCompactPagePadding,
          children: [
            if (liabilitiesList.isNotEmpty) ...[
              ModuleSummaryHeroCard(
                label: 'Total Debt Balance',
                primaryValue: '₹${totalDebt.toStringAsFixed(2)}',
                secondaryLabel: 'Monthly Min',
                secondaryValue: '₹${totalMin.toStringAsFixed(2)}',
                progress: minProgress,
                progressCaptionLeft:
                    'Paid ₹${totalPaid.toStringAsFixed(2)} of ₹${totalMin.toStringAsFixed(2)} min this period',
                progressCaptionRight: '$minPct% met',
                icon: Icons.credit_card_outlined,
                accentStart: const Color(0xFF3730A3),
                accentEnd: const Color(0xFF1E1B4B),
              ),
              const SizedBox(height: kCompactSectionGap),
            ],
            CompactSectionHeader(
              title: 'Liability Accounts',
              subtitle:
                  '${liabilitiesList.length} account${liabilitiesList.length == 1 ? '' : 's'} tracked',
              trailing: FilledButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Liability'),
                onPressed: () => _addOrEditLiability(liabilitiesList),
              ),
            ),
            if (liabilitiesList.isEmpty)
              CompactEmptyState(
                icon: Icons.account_balance_outlined,
                title: 'No liabilities added yet',
                message:
                    'Track loans, credit cards, and minimum payments to monitor your debt-free journey.',
                action: FilledButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add your first liability'),
                  onPressed: () => _addOrEditLiability(liabilitiesList),
                ),
              )
            else
              for (var index = 0; index < liabilitiesList.length; index++)
                _buildLiabilityCard(
                  context,
                  theme,
                  fin,
                  liabilitiesList,
                  paidThisMonth,
                  index,
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiabilityCard(
    BuildContext context,
    ThemeData theme,
    FinanceColors fin,
    List<models.Liability> liabilitiesList,
    Map<int, double> paidThisMonth,
    int index,
  ) {
    final liab = liabilitiesList[index];
    final paid = paidThisMonth[liab.id ?? -1] ?? 0.0;
    final hasMinimum = liab.planned > 0.005;
    final remainingMin = (liab.planned - paid).clamp(0.0, double.infinity);
    final minMet = hasMinimum && remainingMin <= 0.005;
    final minProgress = !hasMinimum
        ? (paid > 0 ? 1.0 : 0.0)
        : (paid / liab.planned).clamp(0.0, 1.0);
    final extraPaid = hasMinimum
        ? (paid - liab.planned).clamp(0.0, double.infinity)
        : 0.0;

    return CompactItemCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CategoryIconBadge(
                  icon: Icons.credit_card_outlined,
                  color: fin.debt,
                  backgroundColor: fin.debtContainer,
                  size: 40,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        liab.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Min payment: ₹${liab.planned.toStringAsFixed(2)}/mo',
                        style: tabularAmountStyle(compactMutedStyle(context)),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: !hasMinimum
                      ? (paid > 0 ? 'Paid' : 'No min')
                      : minMet
                      ? 'Min Paid'
                      : '₹${remainingMin.toStringAsFixed(0)} due',
                  color: !hasMinimum
                      ? (paid > 0
                            ? fin.positive
                            : theme.colorScheme.onSurfaceVariant)
                      : minMet
                      ? fin.positive
                      : fin.warning,
                  backgroundColor: !hasMinimum
                      ? (paid > 0
                            ? fin.positiveContainer
                            : theme.colorScheme.surfaceContainerHigh)
                      : minMet
                      ? fin.positiveContainer
                      : fin.warningContainer,
                  icon: !hasMinimum
                      ? (paid > 0 ? Icons.check_circle_outline : null)
                      : minMet
                      ? Icons.check_circle_outline
                      : Icons.schedule_rounded,
                ),
                PopupMenuButton<String>(
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  tooltip: 'More',
                  onSelected: (value) {
                    if (value == 'edit') {
                      _addOrEditLiability(liabilitiesList, index: index);
                    } else if (value == 'delete') {
                      _removeLiability(liabilitiesList, index);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Edit liability'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.delete_outline),
                        title: Text('Delete liability'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '₹${liab.balance.toStringAsFixed(2)}',
                  style: tabularAmountStyle(
                    theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'balance left',
                  style: compactMutedStyle(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppProgressBar(
              value: minProgress,
              height: 8,
              color: minMet ? fin.positive : fin.debt,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Paid this period: ₹${paid.toStringAsFixed(2)}',
                  style: tabularAmountStyle(compactMutedStyle(context)),
                ),
                if (extraPaid > 0.005)
                  Text(
                    '+₹${extraPaid.toStringAsFixed(2)} extra',
                    style: tabularAmountStyle(
                      theme.textTheme.bodySmall?.copyWith(
                        color: fin.positive,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                icon: Icon(
                  minMet ? Icons.bolt_rounded : Icons.payment_rounded,
                  size: 18,
                ),
                label: Text(minMet ? 'Make Extra Payment' : 'Make Payment'),
                onPressed: () => _openPaymentDialog(liab, paid),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
