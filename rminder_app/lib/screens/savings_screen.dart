import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../db/rminder_database.dart';
import '../models/models.dart' as models;
import '../utils/currency_input_formatter.dart';
import '../utils/mutation_guard.dart';
import '../theme/app_theme.dart';
import '../widgets/compact_cards.dart';
import '../main.dart' show buildGlobalAppBarActions;
import '../main.dart' as app;
import '../utils/ui_intents.dart';

class SavingsScreen extends StatefulWidget {
  const SavingsScreen({super.key});

  @override
  State<SavingsScreen> createState() => _SavingsScreenState();
}

class _SavingsScreenState extends State<SavingsScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadFunds() async {
    if (!mounted) return;
    await Provider.of<AppState>(context, listen: false).loadAllData();
  }

  void _addOrEditFund(List<models.SinkingFund> funds, {int? index}) {
    final isEdit = index != null;
    final fund = isEdit ? funds[index] : null;
    final nameCtrl = TextEditingController(text: fund?.name ?? '');
    final targetCtrl = TextEditingController(
      text: (fund?.targetAmount ?? 0).toStringAsFixed(2),
    );
    final balanceCtrl = TextEditingController(
      text: (fund?.balance ?? 0).toStringAsFixed(2),
    );
    final monthlyCtrl = TextEditingController(
      text: (fund?.monthlyContribution ?? 0).toStringAsFixed(2),
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEdit ? 'Edit Fund' : 'Add Fund'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Fund Name'),
                maxLength: 20,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: targetCtrl,
                decoration: const InputDecoration(
                  labelText: 'Target Amount',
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
                controller: balanceCtrl,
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
                controller: monthlyCtrl,
                decoration: const InputDecoration(
                  labelText: 'Monthly Contribution',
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
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final target =
                  double.tryParse(targetCtrl.text.trim().replaceAll(',', '')) ??
                  0;
              final bal =
                  double.tryParse(
                    balanceCtrl.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              final monthly =
                  double.tryParse(
                    monthlyCtrl.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              if (name.isEmpty || target <= 0 || bal < 0 || monthly < 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter valid values.')),
                );
                return;
              }
              await runGuardedMutation(
                context: context,
                failureMessage: isEdit
                    ? 'Failed to update fund.'
                    : 'Failed to add fund.',
                action: () async {
                  if (!isEdit) {
                    final catId = await RMinderDatabase.instance
                        .ensureSavingsCategory(name, monthly: monthly);
                    await RMinderDatabase.instance.insertSinkingFund(
                      models.SinkingFund(
                        name: name,
                        targetAmount: target,
                        balance: bal > target ? target : bal,
                        monthlyContribution: monthly,
                        budgetCategoryId: catId,
                      ),
                    );
                  } else {
                    final existing = funds[index];
                    // If fund has no linked category yet (legacy records), ensure one exists now
                    int? catId = existing.budgetCategoryId;
                    catId ??= await RMinderDatabase.instance
                        .ensureSavingsCategory(name, monthly: monthly);
                    await RMinderDatabase.instance.updateSinkingFund(
                      models.SinkingFund(
                        id: existing.id,
                        name: name,
                        targetAmount: target,
                        balance: bal > target ? target : bal,
                        monthlyContribution: monthly,
                        budgetCategoryId: catId,
                      ),
                    );
                  }
                  await _loadFunds();
                  await app.syncWidgetCategories();
                  UiIntents.categoriesChangedEvent.value++;
                },
                onSuccess: () async {
                  if (context.mounted) Navigator.pop(context);
                },
              );
            },
            child: Text(isEdit ? 'Save' : 'Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteFund(List<models.SinkingFund> funds, int index) async {
    final fund = funds[index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Fund'),
        content: Text(
          'Delete "${fund.name}" and its linked category and transactions? This cannot be undone.',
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
      failureMessage: 'Failed to delete fund.',
      action: () async {
        await RMinderDatabase.instance.deleteSinkingFundCascade(fund.id!);
        await _loadFunds();
      },
      onSuccess: () async {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fund "${fund.name}" deleted.')));
      },
    );
  }

  Future<void> _contribute(
    List<models.SinkingFund> funds,
    Map<int, double> contribThisMonth,
    int index,
  ) async {
    final fund = funds[index];
    final contributed = contribThisMonth[fund.id!] ?? 0.0;
    final appState = Provider.of<AppState>(context, listen: false);
    final remainingToTarget = (fund.targetAmount - fund.balance).clamp(
      0.0,
      double.infinity,
    );
    if (remainingToTarget <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fund "${fund.name}" has already reached its target goal of \u20b9${fund.targetAmount.toStringAsFixed(2)}.',
          ),
        ),
      );
      return;
    }
    final effectiveMonthlyPlan = fund.monthlyContribution.clamp(
      0.0,
      remainingToTarget,
    );
    final remainingPlan = (effectiveMonthlyPlan - contributed).clamp(
      0.0,
      remainingToTarget,
    );
    final ctrl = TextEditingController(text: remainingPlan.toStringAsFixed(2));
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Contribute to ${fund.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Remaining needed to target: \u20b9${remainingToTarget.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Remaining planned this month: \u20b9${remainingPlan.toStringAsFixed(2)}',
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Amount to contribute',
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
                  double.tryParse(ctrl.text.trim().replaceAll(',', '')) ?? 0;
              if (amt <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Enter a valid amount.')),
                );
                return;
              }
              if (amt > remainingToTarget) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Amount exceeds remaining target of \u20b9${remainingToTarget.toStringAsFixed(2)}.',
                    ),
                  ),
                );
                return;
              }
              await runGuardedMutation(
                context: context,
                failureMessage: 'Failed to contribute to fund.',
                action: () async {
                  await RMinderDatabase.instance.contributeToFund(fund, amt);
                  await appState.loadAllData();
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

  Future<void> _withdraw(List<models.SinkingFund> funds, int index) async {
    final fund = funds[index];
    final appState = Provider.of<AppState>(context, listen: false);
    final ctrl = TextEditingController(text: '0.00');
    final noteCtrl = TextEditingController(text: '');
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Spend from ${fund.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Available: \u20b9${fund.balance.toStringAsFixed(2)}'),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Amount to spend',
                prefixText: '₹ ',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
                signed: false,
              ),
              inputFormatters: [CurrencyInputFormatter()],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
              maxLength: 40,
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
                  double.tryParse(ctrl.text.trim().replaceAll(',', '')) ?? 0;
              if (amt <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Enter a valid amount.')),
                );
                return;
              }
              if (amt > fund.balance) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Amount exceeds available balance.'),
                  ),
                );
                return;
              }
              await runGuardedMutation(
                context: context,
                failureMessage: 'Failed to spend from fund.',
                action: () async {
                  await RMinderDatabase.instance.spendFromFund(
                    fund,
                    amt,
                    note: noteCtrl.text.trim().isEmpty
                        ? null
                        : noteCtrl.text.trim(),
                  );
                  await appState.loadAllData();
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

  @override
  Widget build(BuildContext context) {
    final appState = Provider.of<AppState>(context);
    final funds = appState.sinkingFunds;
    final contribThisMonth = appState.contributedToFundsThisMonth;
    final theme = Theme.of(context);
    final fin = context.financeColors;

    final totalSaved = funds.fold<double>(0.0, (s, f) => s + f.balance);
    final totalTarget = funds.fold<double>(0.0, (s, f) => s + f.targetAmount);
    final totalMonthlyPlan = funds.fold<double>(
      0.0,
      (s, f) => s + f.monthlyContribution,
    );
    final totalContributed = funds.fold<double>(
      0.0,
      (s, f) => s + (contribThisMonth[f.id ?? -1] ?? 0.0),
    );
    final overallProgress = totalTarget <= 0
        ? 0.0
        : (totalSaved / totalTarget).clamp(0.0, 1.0);
    final overallPct = (overallProgress * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Savings'),
        actions: buildGlobalAppBarActions(context),
      ),
      body: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: ListView(
          controller: _scroll,
          padding: kCompactPagePadding,
          children: [
            if (funds.isNotEmpty) ...[
              ModuleSummaryHeroCard(
                label: 'Total Saved',
                primaryValue: '₹${totalSaved.toStringAsFixed(2)}',
                secondaryLabel: 'Target Goal',
                secondaryValue: '₹${totalTarget.toStringAsFixed(2)}',
                progress: overallProgress,
                progressCaptionLeft:
                    'Contributed ₹${totalContributed.toStringAsFixed(2)} / ₹${totalMonthlyPlan.toStringAsFixed(2)} plan',
                progressCaptionRight: '$overallPct% funded',
                icon: Icons.savings_outlined,
              ),
              const SizedBox(height: kCompactSectionGap),
            ],
            CompactSectionHeader(
              title: 'Savings Funds',
              subtitle:
                  '${funds.length} fund${funds.length == 1 ? '' : 's'} active',
              trailing: FilledButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Fund'),
                onPressed: () => _addOrEditFund(funds),
              ),
            ),
            if (funds.isEmpty)
              CompactEmptyState(
                icon: Icons.savings_outlined,
                title: 'No savings funds yet',
                message:
                    'Create a sinking fund for emergencies, travel, or upcoming big purchases.',
                action: FilledButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Create your first fund'),
                  onPressed: () => _addOrEditFund(funds),
                ),
              )
            else
              for (var index = 0; index < funds.length; index++)
                _buildFundCard(
                  context,
                  theme,
                  fin,
                  funds,
                  contribThisMonth,
                  index,
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildFundCard(
    BuildContext context,
    ThemeData theme,
    FinanceColors fin,
    List<models.SinkingFund> funds,
    Map<int, double> contribThisMonth,
    int index,
  ) {
    final f = funds[index];
    final progress = f.targetAmount <= 0
        ? 0.0
        : (f.balance / f.targetAmount).clamp(0.0, 1.0);
    final pct = (progress * 100).round();
    final contributed = contribThisMonth[f.id ?? -1] ?? 0.0;
    final remainingToTarget = (f.targetAmount - f.balance).clamp(
      0.0,
      double.infinity,
    );
    final goalReached = remainingToTarget <= 0.005;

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
                  icon: goalReached
                      ? Icons.emoji_events_outlined
                      : Icons.savings_outlined,
                  color: goalReached ? fin.positive : fin.savings,
                  backgroundColor: goalReached
                      ? fin.positiveContainer
                      : fin.savingsContainer,
                  size: 40,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        goalReached
                            ? 'Target goal reached'
                            : '₹${remainingToTarget.toStringAsFixed(2)} remaining to target',
                        style: tabularAmountStyle(
                          theme.textTheme.bodySmall?.copyWith(
                            color: goalReached
                                ? fin.positive
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: goalReached
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: goalReached ? 'Reached' : '$pct%',
                  color: goalReached ? fin.positive : fin.savings,
                  backgroundColor: goalReached
                      ? fin.positiveContainer
                      : fin.savingsContainer,
                  icon: goalReached ? Icons.check_circle_outline : null,
                ),
                PopupMenuButton<String>(
                  iconSize: 20,
                  padding: EdgeInsets.zero,
                  tooltip: 'More',
                  onSelected: (value) {
                    if (value == 'edit') {
                      _addOrEditFund(funds, index: index);
                    } else if (value == 'delete') {
                      _deleteFund(funds, index);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Edit fund'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.delete_outline),
                        title: Text('Delete fund'),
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
                  '₹${f.balance.toStringAsFixed(2)}',
                  style: tabularAmountStyle(
                    theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'of ₹${f.targetAmount.toStringAsFixed(2)}',
                  style: tabularAmountStyle(compactMutedStyle(context)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AppProgressBar(
              value: progress,
              height: 8,
              color: goalReached ? fin.positive : theme.colorScheme.primary,
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Monthly plan: ₹${f.monthlyContribution.toStringAsFixed(2)}',
                  style: tabularAmountStyle(compactMutedStyle(context)),
                ),
                Text(
                  'This period: ₹${contributed.toStringAsFixed(2)}',
                  style: tabularAmountStyle(
                    theme.textTheme.bodySmall?.copyWith(
                      color: contributed >= f.monthlyContribution &&
                              f.monthlyContribution > 0
                          ? fin.positive
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Contribute'),
                    onPressed: () =>
                        _contribute(funds, contribThisMonth, index),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.remove_rounded, size: 18),
                    label: const Text('Spend'),
                    onPressed: f.balance <= 0
                        ? null
                        : () => _withdraw(funds, index),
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
