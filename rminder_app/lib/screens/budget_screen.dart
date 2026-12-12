import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../db/rminder_database.dart';
import '../models/models.dart' as models;
import '../utils/logger.dart';
import '../utils/mutation_guard.dart';
import '../services/overview_input_selector_service.dart';
import '../services/overview_metrics_service.dart';
import '../theme/app_theme.dart';
import '../widgets/charts.dart';
import '../widgets/compact_cards.dart';
import '../widgets/overview_hero_card.dart';
import '../main.dart' show TabSwitcher; // reuse the inherited widget
import '../utils/currency_input_formatter.dart';
import '../main.dart' show buildGlobalAppBarActions;

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});
  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  final ScrollController _budgetScroll = ScrollController();
  double _carryIncome = 0.0; // one-time income for the active period

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshBudgetData();
    });
  }

  @override
  void dispose() {
    _budgetScroll.dispose();
    super.dispose();
  }

  Future<void> _loadCarryIncome() async {
    try {
      final appState = Provider.of<AppState>(context, listen: false);
      // Wait for the next tick to prevent markNeedsBuild during build errors
      await Future.delayed(Duration.zero);
      // Ensure data is loaded
      if (appState.activePeriodStart == null) {
        await appState.loadAllData();
      }
      final d = appState.activePeriodStart;
      if (d != null) {
        final key =
            'carry_income:${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        final str = await RMinderDatabase.instance.getSetting(key);
        final val = double.tryParse(str ?? '0') ?? 0.0;
        if (mounted) setState(() => _carryIncome = val);
      }
    } catch (e, st) {
      logError(e, st);
    }
  }

  Future<void> _refreshBudgetData() async {
    try {
      final appState = Provider.of<AppState>(context, listen: false);
      await appState.refresh();
      if (!mounted) return;
      await _loadCarryIncome();
    } catch (e, st) {
      logError(e, st);
    }
  }

  double totalIncome(AppState state) =>
      state.incomeSources.fold(0.0, (s, i) => s + i.amount) + _carryIncome;

  DateTime _activePeriodEndExclusive() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
  }

  double _extraDebtPaymentsForActivePeriod(AppState state) {
    if (state.activePeriodStart == null) return 0.0;
    final paidByLiability = AppState.computePaidByLiabilityForPeriod(
      liabilities: state.liabilities,
      transactions: state.transactions,
      periodStart: state.activePeriodStart!,
      periodEndExclusive: _activePeriodEndExclusive(),
    );

    double extraDebt = 0.0;
    for (final liab in state.liabilities.where((l) => !l.isArchived)) {
      final liabId = liab.id;
      if (liabId == null) continue;
      final paid = paidByLiability[liabId] ?? 0.0;
      final over = paid - liab.planned;
      if (over > 0) {
        extraDebt += over;
      }
    }
    return extraDebt;
  }

  double _extraFundContributionsForActivePeriod(AppState state) {
    double extraFunds = 0.0;
    for (final fund in state.sinkingFunds) {
      final fundId = fund.id;
      if (fundId == null) continue;
      final contributed = state.contributedToFundsThisMonth[fundId] ?? 0.0;
      final over = contributed - fund.monthlyContribution;
      if (over > 0) {
        extraFunds += over;
      }
    }
    return extraFunds;
  }

  // Compute extras beyond plan for debts and funds within the active period
  double _extrasBeyondPlanForActivePeriod(AppState state) {
    final extraDebt = _extraDebtPaymentsForActivePeriod(state);
    final extraFunds = _extraFundContributionsForActivePeriod(state);
    final extras = extraDebt + extraFunds;
    return extras > 0 ? extras : 0.0;
  }

  Future<void> _showAddIncomeSourceDialog() async {
    final nameController = TextEditingController();
    final amountController = TextEditingController(text: '0.00');
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Income Source'),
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
                        labelText: 'Income Name',
                      ),
                      maxLength: 15,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (nameController.text.length >= 15)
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
                  ],
                );
              },
            ),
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
              final amount = double.tryParse(amountController.text.trim()) ?? 0;
              if (name.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Name cannot be empty.')),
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
                failureMessage: 'Failed to add income source.',
                action: () async {
                  await RMinderDatabase.instance.insertIncomeSource(
                    models.IncomeSource(name: name, amount: amount),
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

  Future<void> _showEditCarryIncomeDialog() async {
    final state = Provider.of<AppState>(context, listen: false);
    if (state.activePeriodStart == null) return;
    final controller = TextEditingController(
      text: _carryIncome.toStringAsFixed(2),
    );
    final period = state.activePeriodStart!;
    final key =
        'carry_income:${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}-${period.day.toString().padLeft(2, '0')}';
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Carry-forward Income'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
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
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount = double.tryParse(controller.text.trim()) ?? 0.0;
              await runGuardedMutation(
                context: context,
                failureMessage: 'Failed to save carry-forward income.',
                action: () async {
                  await RMinderDatabase.instance.setSetting(
                    key,
                    amount.toStringAsFixed(2),
                  );
                },
                onSuccess: () async {
                  if (!mounted) return;
                  setState(() => _carryIncome = amount);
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

  Future<void> _deleteCarryIncome() async {
    final state = Provider.of<AppState>(context, listen: false);
    if (state.activePeriodStart == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete carry-forward?'),
        content: const Text(
          'This removes the one-time carry-forward amount for this active period.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final period = state.activePeriodStart!;
    final key =
        'carry_income:${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}-${period.day.toString().padLeft(2, '0')}';
    await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to delete carry-forward income.',
      action: () async {
        await RMinderDatabase.instance.deleteSetting(key);
      },
      onSuccess: () async {
        if (!mounted) return;
        setState(() => _carryIncome = 0.0);
      },
    );
  }

  Future<void> _deleteIncomeSource(int id) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Income'),
        content: const Text(
          'Are you sure you want to delete this income source?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldDelete == true && mounted) {
      await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to delete income source.',
        action: () async {
          await RMinderDatabase.instance.deleteIncomeSource(id);
        },
        onSuccess: () async {
          await Provider.of<AppState>(context, listen: false).refresh();
        },
      );
    }
  }

  Future<void> _showEditIncomeSourceDialog(models.IncomeSource source) async {
    final nameController = TextEditingController(text: source.name);
    final amountController = TextEditingController(
      text: source.amount.toStringAsFixed(2),
    );
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Income Source'),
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
                        labelText: 'Income Name',
                      ),
                      maxLength: 15,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (nameController.text.length >= 15)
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
                  ],
                );
              },
            ),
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
              final amount = double.tryParse(amountController.text.trim()) ?? 0;
              if (name.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Name cannot be empty.')),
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
                failureMessage: 'Failed to update income source.',
                action: () async {
                  await RMinderDatabase.instance.updateIncomeSource(
                    models.IncomeSource(
                      id: source.id,
                      name: name,
                      amount: amount,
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

  Future<void> _showAddCategoryDialog() async {
    final state = Provider.of<AppState>(context, listen: false);
    final unbudgeted = state.categories.where((c) => !c.inBudget).toList();
    String selectedCatId = unbudgeted.isNotEmpty
        ? unbudgeted.first.id.toString()
        : 'new';

    final nameController = TextEditingController();
    final limitController = TextEditingController(text: '0.00');
    double sliderValue = 0;
    final allocated = state.categories
        .where((c) => c.inBudget)
        .fold<double>(0.0, (s, c) => s + c.budgetLimit);
    final extras = _extrasBeyondPlanForActivePeriod(state);
    final available = totalIncome(state) - allocated - extras;
    final double maxValue = totalIncome(state) > 0
        ? (available.clamp(0.0, totalIncome(state))).toDouble()
        : 10000.0;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Budget Category'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (unbudgeted.isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: selectedCatId,
                              decoration: const InputDecoration(
                                labelText: 'Select Category',
                              ),
                              items: [
                                ...unbudgeted.map(
                                  (c) => DropdownMenuItem(
                                    value: c.id.toString(),
                                    child: Text(c.name),
                                  ),
                                ),
                                const DropdownMenuItem(
                                  value: 'new',
                                  child: Text('+ Create New Category'),
                                ),
                              ],
                              onChanged: (val) {
                                setState(() {
                                  selectedCatId = val!;
                                });
                              },
                            ),
                          ),
                          if (selectedCatId != 'new')
                            IconButton(
                              icon: const Icon(
                                Icons.delete_forever,
                                color: Colors.red,
                              ),
                              tooltip: 'Permanently Delete Category',
                              onPressed: () async {
                                final cat = unbudgeted.firstWhere(
                                  (c) => c.id.toString() == selectedCatId,
                                );
                                final hasTransactions = await RMinderDatabase
                                    .instance
                                    .hasTransactionsForCategory(cat.id ?? 0);
                                if (!context.mounted) return;
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text(
                                      'Completely Delete Category?!',
                                    ),
                                    content: Text(
                                      hasTransactions
                                          ? 'WARNING: This inactive category has past transactions. Deleting it completely will PERMANENTLY delete all associated past transactions too! Do you want to proceed?'
                                          : 'Are you sure you want to permanently delete this inactive category?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Delete Permanently'),
                                      ),
                                    ],
                                  ),
                                );

                                if (confirm != true || !context.mounted) return;
                                await runGuardedMutation(
                                  context: context,
                                  failureMessage: 'Failed to delete category.',
                                  action: () async {
                                    await RMinderDatabase.instance
                                        .deleteCategoryCascade(cat.id!);
                                  },
                                  onSuccess: () async {
                                    await Provider.of<AppState>(
                                      context,
                                      listen: false,
                                    ).refresh();
                                    if (!context.mounted) return;
                                    Navigator.pop(
                                      context,
                                    ); // close the Add Budget dialog
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Category completely deleted.',
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (selectedCatId == 'new') ...[
                      TextField(
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'New Category Name',
                        ),
                        maxLength: 15,
                        onChanged: (_) => setState(() {}),
                      ),
                      if (nameController.text.length >= 15)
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
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Monthly Limit',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Avail: ₹${maxValue.toStringAsFixed(2)}',
                          style: tabularAmountStyle(compactMutedStyle(context)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 6,
                        activeTrackColor: Theme.of(context).colorScheme.primary,
                        inactiveTrackColor: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                        thumbColor: Theme.of(context).colorScheme.primary,
                        overlayColor: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.16),
                        valueIndicatorColor: Theme.of(
                          context,
                        ).colorScheme.primary,
                      ),
                      child: Slider(
                        value: sliderValue,
                        min: 0,
                        max: maxValue,
                        divisions: null,
                        label: '₹${sliderValue.toStringAsFixed(2)}',
                        onChanged: (v) {
                          setState(() {
                            sliderValue = v;
                            limitController.text = v.toStringAsFixed(2);
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: limitController,
                      decoration: const InputDecoration(
                        labelText: 'Amount',
                        prefixText: '₹ ',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: false,
                        signed: false,
                      ),
                      inputFormatters: [CurrencyInputFormatter()],
                      onChanged: (val) {
                        final parsed = double.tryParse(val) ?? 0;
                        setState(
                          () => sliderValue = parsed
                              .clamp(0.0, maxValue)
                              .toDouble(),
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final budgetLimit =
                  double.tryParse(
                    limitController.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              if (budgetLimit > 0) {
                if (selectedCatId == 'new') {
                  final name = nameController.text.trim();
                  if (name.isNotEmpty) {
                    await runGuardedMutation(
                      context: context,
                      failureMessage: 'Failed to add budget category.',
                      action: () async {
                        await RMinderDatabase.instance.insertCategory(
                          models.BudgetCategory(
                            name: name,
                            budgetLimit: budgetLimit,
                            spent: 0,
                            inBudget: true,
                          ),
                        );
                      },
                      onSuccess: () async {
                        await Provider.of<AppState>(
                          context,
                          listen: false,
                        ).refresh();
                        if (context.mounted) Navigator.pop(context);
                      },
                    );
                  }
                } else {
                  final cat = unbudgeted.firstWhere(
                    (c) => c.id.toString() == selectedCatId,
                  );
                  await runGuardedMutation(
                    context: context,
                    failureMessage: 'Failed to add category to budget.',
                    action: () async {
                      await RMinderDatabase.instance.updateCategory(
                        models.BudgetCategory(
                          id: cat.id,
                          name: cat.name,
                          budgetLimit: budgetLimit,
                          spent: cat.spent,
                          inBudget: true,
                        ),
                      );
                    },
                    onSuccess: () async {
                      await Provider.of<AppState>(
                        context,
                        listen: false,
                      ).refresh();
                      if (context.mounted) Navigator.pop(context);
                    },
                  );
                }
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _applyPreviousPeriodTemplate() async {
    final state = Provider.of<AppState>(context, listen: false);
    final active = state.activePeriodStart;
    if (active == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Active period is not ready yet.')),
      );
      return;
    }
    final closed = await RMinderDatabase.instance.getClosedMonthsWithClosedAt();
    final candidates =
        closed
            .where(
              (p) => p['closedAt'] != null && p['closedAt']!.isBefore(active),
            )
            .toList()
          ..sort((a, b) => a['closedAt']!.compareTo(b['closedAt']!));
    if (candidates.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No previous closed period found for template copy.'),
        ),
      );
      return;
    }

    final templatePeriod = candidates.last['start']!;
    final periodLabel =
        '${templatePeriod.year}-${templatePeriod.month.toString().padLeft(2, '0')}-${templatePeriod.day.toString().padLeft(2, '0')}';
    if (!mounted) return;
    final shouldApply = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Copy previous period budget?'),
        content: Text(
          'This will copy budget categories and limits from $periodLabel into the current active budget.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Copy'),
          ),
        ],
      ),
    );
    if (shouldApply != true) return;
    if (!mounted) return;

    var touched = 0;
    await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to copy budget template.',
      action: () async {
        touched = await RMinderDatabase.instance.applyBudgetTemplateFromPeriod(
          templatePeriodStart: templatePeriod,
          liabilities: state.liabilities,
          sinkingFunds: state.sinkingFunds,
        );
      },
      onSuccess: () async {
        await state.refresh();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Copied $touched category budget(s) from template.'),
          ),
        );
      },
    );
  }

  Future<void> _showEditCategoryDialog(models.BudgetCategory category) async {
    final state = Provider.of<AppState>(context, listen: false);
    final nameController = TextEditingController(text: category.name);
    double sliderValue = category.budgetLimit;
    final allocatedOthers = state.categories
        .where((c) => c.id != category.id)
        .fold<double>(0.0, (s, c) => s + c.budgetLimit);
    final extras = _extrasBeyondPlanForActivePeriod(state);
    final totalInc = totalIncome(state);
    final available = totalInc - allocatedOthers - extras;
    final double maxValue = totalInc > 0
        ? (available.clamp(0.0, totalInc)).toDouble()
        : 10000.0;
    sliderValue = sliderValue.clamp(0.0, maxValue).toDouble();
    final limitController = TextEditingController(
      text: sliderValue.toStringAsFixed(2),
    );
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Budget Category'),
        content: SizedBox(
          width: 480,
          child: Column(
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
                          labelText: 'Category Name',
                        ),
                        maxLength: 15,
                        onChanged: (_) => setState(() {}),
                      ),
                      if (nameController.text.length >= 15)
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
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Monthly Limit',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            'Max: ₹${maxValue.toStringAsFixed(2)}',
                            style: tabularAmountStyle(
                              compactMutedStyle(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 6,
                          activeTrackColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          inactiveTrackColor: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          thumbColor: Theme.of(context).colorScheme.primary,
                          overlayColor: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.16),
                          valueIndicatorColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                        ),
                        child: Slider(
                          value: sliderValue,
                          min: 0,
                          max: maxValue,
                          divisions: null,
                          label: '₹${sliderValue.toStringAsFixed(2)}',
                          onChanged: (v) {
                            setState(() {
                              sliderValue = v;
                              limitController.text = v.toStringAsFixed(2);
                            });
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: limitController,
                        decoration: const InputDecoration(
                          labelText: 'Amount',
                          prefixText: '₹ ',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: false,
                          signed: false,
                        ),
                        inputFormatters: [CurrencyInputFormatter()],
                        onChanged: (val) {
                          final parsed = double.tryParse(val) ?? 0;
                          setState(
                            () => sliderValue = parsed
                                .clamp(0.0, maxValue)
                                .toDouble(),
                          );
                        },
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
              final name = nameController.text.trim();
              final budgetLimit =
                  double.tryParse(
                    limitController.text.trim().replaceAll(',', ''),
                  ) ??
                  0;
              if (name.isNotEmpty && budgetLimit > 0) {
                await runGuardedMutation(
                  context: context,
                  failureMessage: 'Failed to update category.',
                  action: () async {
                    await RMinderDatabase.instance.updateCategory(
                      models.BudgetCategory(
                        id: category.id,
                        name: name,
                        budgetLimit: budgetLimit,
                        spent: category.spent,
                      ),
                    );
                  },
                  onSuccess: () async {
                    await Provider.of<AppState>(
                      context,
                      listen: false,
                    ).refresh();
                    if (context.mounted) Navigator.pop(context);
                  },
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _removeFromBudget(models.BudgetCategory category) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove from Budget?'),
        content: const Text(
          'This will remove the category from the active budget, but keep your past transactions safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (shouldRemove == true && mounted) {
      await runGuardedMutation(
        context: context,
        failureMessage: 'Failed to remove category from budget.',
        action: () async {
          await RMinderDatabase.instance.updateCategory(
            models.BudgetCategory(
              id: category.id,
              name: category.name,
              budgetLimit: category.budgetLimit,
              spent: category.spent,
              inBudget: false,
            ),
          );
        },
        onSuccess: () async {
          await Provider.of<AppState>(context, listen: false).refresh();
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Budget'),
        actions: buildGlobalAppBarActions(context),
      ),
      body: Consumer<AppState>(
        builder: (context, appState, child) {
          if (appState.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final totalInc = totalIncome(appState);
          final categories = appState.categories
              .where((c) => c.inBudget)
              .toList();
          final incomeSources = appState.incomeSources;
          final sinkingFunds = appState.sinkingFunds;
          final liabilities = appState.liabilities;
          final theme = Theme.of(context);
          final fin = context.financeColors;

          final selection = selectActiveOverviewSelection(
            categories: categories,
            transactions: appState.transactions,
            liabilities: liabilities,
            sinkingFunds: sinkingFunds,
            periodStart: appState.activePeriodStart,
            periodEndExclusive: _activePeriodEndExclusive(),
          );

          final expenseCategories = categories
              .where(
                (c) =>
                    !liabilities.any((l) => l.budgetCategoryId == c.id) &&
                    !sinkingFunds.any((f) => f.budgetCategoryId == c.id),
              )
              .toList();

          return Scrollbar(
            controller: _budgetScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _budgetScroll,
              padding: kCompactPagePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSummaryDashboard(
                    context,
                    totalInc,
                    selection,
                    appState,
                  ),
                  const SizedBox(height: kCompactSectionGap),
                  // Income Section
                  CompactSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CompactSectionHeader(
                          title: 'Income',
                          subtitle: incomeSources.isEmpty && _carryIncome <= 0
                              ? 'Add your income sources'
                              : 'Total ₹${totalInc.toStringAsFixed(2)} this period',
                          trailing: FilledButton.tonalIcon(
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add'),
                            onPressed: _showAddIncomeSourceDialog,
                          ),
                        ),
                        if (_carryIncome > 0)
                          CompactSubItemTile(
                            onTap: _showEditCarryIncomeDialog,
                            child: Row(
                              children: [
                                CategoryIconBadge(
                                  icon: Icons.forward_to_inbox_rounded,
                                  color: fin.positive,
                                  backgroundColor: fin.positiveContainer,
                                  size: 38,
                                  iconSize: 19,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Carry-forward',
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Text(
                                        'One-time period rollover',
                                        style: compactMutedStyle(context),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '₹${_carryIncome.toStringAsFixed(2)}',
                                  style: tabularAmountStyle(
                                    theme.textTheme.titleMedium?.copyWith(
                                      color: fin.positive,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  iconSize: 20,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onSelected: (value) {
                                    if (value == 'edit') {
                                      _showEditCarryIncomeDialog();
                                    } else if (value == 'delete') {
                                      _deleteCarryIncome();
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
                        if (incomeSources.isEmpty)
                          const CompactEmptyState(
                            icon: Icons.payments_outlined,
                            title: 'No income sources yet',
                            message:
                                'Add at least one source to start allocating your budget.',
                          )
                        else
                          ...incomeSources.map(
                            (src) => CompactSubItemTile(
                              onTap: () => _showEditIncomeSourceDialog(src),
                              child: Row(
                                children: [
                                  CategoryIconBadge(
                                    icon: Icons.account_balance_wallet_outlined,
                                    color: fin.positive,
                                    backgroundColor: fin.positiveContainer,
                                    size: 38,
                                    iconSize: 19,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      src.name,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '₹${src.amount.toStringAsFixed(2)}',
                                    style: tabularAmountStyle(
                                      theme.textTheme.titleMedium?.copyWith(
                                        color: fin.positive,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    iconSize: 20,
                                    padding: EdgeInsets.zero,
                                    onSelected: (value) {
                                      if (value == 'edit') {
                                        _showEditIncomeSourceDialog(src);
                                      } else if (value == 'delete') {
                                        _deleteIncomeSource(src.id!);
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
                      ],
                    ),
                  ),
                  // Budget Plan Section
                  CompactSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CompactSectionHeader(
                          title: 'Budget Plan',
                          subtitle: 'Expenses, liabilities & savings',
                          trailing: Wrap(
                            spacing: 6,
                            children: [
                              IconButton.outlined(
                                tooltip: 'Copy last period template',
                                icon: const Icon(Icons.copy_all, size: 19),
                                onPressed: _applyPreviousPeriodTemplate,
                              ),
                              FilledButton.icon(
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Add'),
                                onPressed: () {
                                  if (totalInc == 0) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Please add your income before adding a budget category.',
                                        ),
                                      ),
                                    );
                                  } else {
                                    _showAddCategoryDialog();
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        _BudgetSubGroupHeader(
                          icon: Icons.shopping_bag_outlined,
                          label: 'Expenses',
                          count: expenseCategories.length,
                          color: fin.expense,
                        ),
                        const SizedBox(height: 8),
                        if (expenseCategories.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              'No expense categories added yet.',
                              style: compactMutedStyle(context),
                            ),
                          )
                        else
                          ...expenseCategories.map((category) {
                            final spent =
                                selection.spentByCategory[category.id ?? -1] ??
                                0.0;
                            final remaining = category.budgetLimit - spent;
                            final isOver = remaining < -0.005;
                            return CompactSubItemTile(
                              key: ValueKey(category.id),
                              onTap: () => _showEditCategoryDialog(category),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      CategoryIconBadge(
                                        icon: Icons.shopping_bag_outlined,
                                        color: fin.expense,
                                        backgroundColor: fin.expenseContainer,
                                        size: 36,
                                        iconSize: 18,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              category.name,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Limit: ₹${category.budgetLimit.toStringAsFixed(2)}',
                                              style: tabularAmountStyle(
                                                compactMutedStyle(context),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            isOver
                                                ? '-₹${remaining.abs().toStringAsFixed(2)}'
                                                : '₹${remaining.toStringAsFixed(2)}',
                                            style: tabularAmountStyle(
                                              theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    color: isOver
                                                        ? fin.negative
                                                        : fin.positive,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                            ),
                                          ),
                                          Text(
                                            isOver ? 'over' : 'left',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                      PopupMenuButton<String>(
                                        iconSize: 20,
                                        padding: EdgeInsets.zero,
                                        onSelected: (value) {
                                          if (value == 'edit') {
                                            _showEditCategoryDialog(category);
                                          } else if (value == 'remove') {
                                            _removeFromBudget(category);
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: ListTile(
                                              dense: true,
                                              leading: Icon(
                                                Icons.edit_outlined,
                                              ),
                                              title: Text('Edit limit'),
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'remove',
                                            child: ListTile(
                                              dense: true,
                                              leading: Icon(
                                                Icons.remove_circle_outline,
                                              ),
                                              title: Text('Remove from budget'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  ThermometerBar(
                                    value: spent,
                                    max: category.budgetLimit <= 0
                                        ? 1
                                        : category.budgetLimit,
                                    height: 7,
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Spent ₹${spent.toStringAsFixed(2)}',
                                        style: tabularAmountStyle(
                                          compactMutedStyle(context),
                                        ),
                                      ),
                                      Text(
                                        category.budgetLimit > 0
                                            ? '${((spent / category.budgetLimit) * 100).round()}%'
                                            : '0%',
                                        style: tabularAmountStyle(
                                          compactMutedStyle(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                        const SizedBox(height: 14),
                        _BudgetSubGroupHeader(
                          icon: Icons.credit_card_outlined,
                          label: 'Liabilities',
                          count: liabilities.length,
                          color: fin.debt,
                        ),
                        const SizedBox(height: 8),
                        if (liabilities.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              'No liabilities added yet.',
                              style: compactMutedStyle(context),
                            ),
                          )
                        else
                          ...liabilities.map(
                            (liab) => CompactSubItemTile(
                              key: ValueKey('liab-${liab.id}'),
                              onTap: () =>
                                  TabSwitcher.of(context)?.switchTo(3),
                              child: Row(
                                children: [
                                  CategoryIconBadge(
                                    icon: Icons.credit_card_outlined,
                                    color: fin.debt,
                                    backgroundColor: fin.debtContainer,
                                    size: 36,
                                    iconSize: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          liab.name,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'Minimum payment',
                                          style: compactMutedStyle(context),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '₹${liab.planned.toStringAsFixed(2)}',
                                    style: tabularAmountStyle(
                                      theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 20,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        _BudgetSubGroupHeader(
                          icon: Icons.savings_outlined,
                          label: 'Savings',
                          count: sinkingFunds.length,
                          color: fin.savings,
                        ),
                        const SizedBox(height: 8),
                        if (sinkingFunds.isEmpty)
                          Text(
                            'No savings funds added yet.',
                            style: compactMutedStyle(context),
                          )
                        else
                          ...sinkingFunds.map(
                            (fund) => CompactSubItemTile(
                              key: ValueKey('fund-${fund.id}'),
                              onTap: () =>
                                  TabSwitcher.of(context)?.switchTo(2),
                              child: Row(
                                children: [
                                  CategoryIconBadge(
                                    icon: Icons.savings_outlined,
                                    color: fin.savings,
                                    backgroundColor: fin.savingsContainer,
                                    size: 36,
                                    iconSize: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          fund.name,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          'Monthly target',
                                          style: compactMutedStyle(context),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '₹${fund.monthlyContribution.toStringAsFixed(2)}',
                                    style: tabularAmountStyle(
                                      theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 20,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryDashboard(
    BuildContext context,
    double totalInc,
    ActiveOverviewSelection selection,
    AppState appState,
  ) {
    final metrics = calculateOverviewMetrics(
      selection.categories.map(
        (c) => OverviewMetricItem(
          planned: c.budgetLimit,
          spent: selection.spentByCategory[c.id!] ?? 0.0,
        ),
      ),
    );
    final spendingCategoryBudget = metrics.planned;
    final plannedDebt = appState.liabilities
        .where((l) => !l.isArchived)
        .fold<double>(0.0, (sum, l) => sum + l.planned);
    final plannedFunds = appState.sinkingFunds.fold<double>(
      0.0,
      (sum, f) {
        final remainingToTarget = (f.targetAmount - f.balance).clamp(
          0.0,
          double.infinity,
        );
        final effectivePlan = f.monthlyContribution.clamp(
          0.0,
          remainingToTarget,
        );
        return sum + effectivePlan;
      },
    );

    final extraDebtPayments = _extraDebtPaymentsForActivePeriod(appState);
    final extraFundContributions = _extraFundContributionsForActivePeriod(
      appState,
    );
    final zeroBasedSummary = calculateZeroBasedBudgetSummary(
      income: totalInc,
      baseCategoryBudget: spendingCategoryBudget,
      plannedDebt: plannedDebt,
      plannedFunds: plannedFunds,
      extraDebt: extraDebtPayments,
      extraFunds: extraFundContributions,
    );

    final overageEntries = selection.categories
        .where((c) {
          final spent = selection.spentByCategory[c.id!] ?? 0.0;
          return spent - c.budgetLimit > 0.01;
        })
        .map((c) {
          final spent = selection.spentByCategory[c.id!] ?? 0.0;
          return spent - c.budgetLimit;
        })
        .toList();
    final overageTotal = overageEntries.fold<double>(0.0, (s, v) => s + v);

    final fundShortfalls = appState.sinkingFunds
        .map((f) {
          final contributed = appState.contributedToFundsThisMonth[f.id] ?? 0.0;
          final remainingToTarget = (f.targetAmount - f.balance).clamp(
            0.0,
            double.infinity,
          );
          final effectivePlan = f.monthlyContribution.clamp(
            0.0,
            remainingToTarget,
          );
          return effectivePlan - contributed;
        })
        .where((shortfall) => shortfall > 0.01)
        .toList();
    final totalFundShortfall = fundShortfalls.fold<double>(
      0.0,
      (s, v) => s + v,
    );

    final alerts = <OverviewAlert>[
      if (zeroBasedSummary.isUnderAllocated)
        OverviewAlert(
          message:
              '₹${zeroBasedSummary.unallocated.toStringAsFixed(2)} is still unallocated.',
          severity: OverviewAlertSeverity.warning,
        ),
      if (zeroBasedSummary.isOverAllocated)
        OverviewAlert(
          message:
              'Budget exceeds income by ₹${zeroBasedSummary.unallocated.abs().toStringAsFixed(2)}.',
          severity: OverviewAlertSeverity.error,
        ),
      if (overageEntries.isNotEmpty)
        OverviewAlert(
          message:
              '${overageEntries.length} category overage(s), total ₹${overageTotal.toStringAsFixed(2)}.',
          severity: OverviewAlertSeverity.error,
        ),
      if (fundShortfalls.isNotEmpty)
        OverviewAlert(
          message:
              '${fundShortfalls.length} savings goal shortfall(s), total ₹${totalFundShortfall.toStringAsFixed(2)}.',
          severity: OverviewAlertSeverity.warning,
        ),
    ];

    return OverviewHeroCard(
      title: 'Budget Overview',
      income: totalInc,
      planned: zeroBasedSummary.plannedTotal,
      unallocated: zeroBasedSummary.unallocated,
      spent: metrics.spent,
      remaining: metrics.remaining,
      progress: metrics.progress,
      isOverBudget: metrics.isOverBudget,
      isBalanced: zeroBasedSummary.isBalanced,
      isUnderAllocated: zeroBasedSummary.isUnderAllocated,
      alerts: alerts,
    );
  }
}

class _BudgetSubGroupHeader extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final Color color;

  const _BudgetSubGroupHeader({
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
