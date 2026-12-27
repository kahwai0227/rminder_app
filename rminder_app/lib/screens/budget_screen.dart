import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../db/rminder_database.dart';
import '../main.dart' show TabSwitcher, buildGlobalAppBarActions;
import '../providers/app_state.dart';
import '../services/notification_capture_service.dart';
import '../services/period_summary_service.dart';
import '../services/transaction_notification_parser.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/mutation_guard.dart';
import '../utils/ui_intents.dart';
import '../widgets/compact_cards.dart';
import '../widgets/sheets/budget_sheets.dart';
import '../widgets/sheets/transaction_form_sheet.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  final ScrollController _budgetScroll = ScrollController();
  final GlobalKey _expensesSectionKey = GlobalKey();
  bool _incomeExpanded = false;
  bool _onboardingDismissed = false;

  @override
  void dispose() {
    _budgetScroll.dispose();
    super.dispose();
  }

  void _scrollToExpenses() {
    final targetCtx = _expensesSectionKey.currentContext;
    if (targetCtx != null) {
      Scrollable.ensureVisible(
        targetCtx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _handleAddCategory(BuildContext context, double totalIncome) {
    if (totalIncome <= 0.005) {
      showUndoSnackBar(
        context,
        message: 'Add your income first to start assigning.',
        undoLabel: 'Add Income',
        onUndo: () => showIncomeFormSheet(context),
      );
      return;
    }
    showCategoryFormSheet(context);
  }

  void _handleQuickLog(BuildContext context) {
    final appState = context.read<AppState>();
    if (appState.categories.isEmpty) {
      final hasIncome = appState.activePeriodSummary.income > 0.005;
      showUndoSnackBar(
        context,
        message: hasIncome
            ? 'Add a category first to log spending.'
            : 'Add your income first, then a category to log spending.',
        undoLabel: hasIncome ? 'Add Category' : 'Add Income',
        onUndo: () => hasIncome
            ? showCategoryFormSheet(context)
            : showIncomeFormSheet(context),
      );
      return;
    }
    showTransactionFormSheet(context);
  }

  Future<void> _applyPreviousPeriodTemplate() async {
    final appState = context.read<AppState>();
    final active = appState.activePeriodStart;
    if (active == null) {
      showUndoSnackBar(context, message: 'Active period is not ready yet.');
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

    if (!mounted) return;
    if (candidates.isEmpty) {
      showUndoSnackBar(
        context,
        message: 'No previous closed period found to copy.',
      );
      return;
    }

    final templatePeriod = candidates.last['start']!;
    final periodLabel = AppFormatters.formatShortDate(templatePeriod);
    final shouldApply = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Copy previous period budget?'),
        content: Text(
          'Copies category limits from $periodLabel into this active period.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Copy'),
          ),
        ],
      ),
    );
    if (shouldApply != true || !mounted) return;

    var touched = 0;
    await runGuardedMutation(
      context: context,
      failureMessage: 'Failed to copy budget template.',
      action: () async {
        touched = await RMinderDatabase.instance.applyBudgetTemplateFromPeriod(
          templatePeriodStart: templatePeriod,
          liabilities: appState.liabilities,
          sinkingFunds: appState.sinkingFunds,
        );
        await appState.refresh();
        await appState.syncWidgetCategories();
        UiIntents.categoriesChangedEvent.value++;
      },
      onSuccess: () async {
        if (!mounted) return;
        showUndoSnackBar(
          context,
          message: 'Copied $touched category budget(s) from $periodLabel.',
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Budget'),
        actions: buildGlobalAppBarActions(context),
      ),
      floatingActionButton: SizedBox(
        height: 44,
        child: FloatingActionButton.extended(
          heroTag: 'budget_quick_log_fab',
          onPressed: () => _handleQuickLog(context),
          icon: const Icon(Icons.add_rounded, size: 19),
          label: const Text('Log'),
        ),
      ),
      body: Selector<AppState, (bool, int, String)>(
        selector: (_, s) => (s.isLoading, s.dataVersion, s.currencyCode),
        builder: (context, slice, _) {
          final isLoading = slice.$1;
          final currencyCode = slice.$3;
          final appState = context.read<AppState>();

          if (isLoading && appState.dataVersion == 0) {
            return const Center(child: CircularProgressIndicator());
          }

          final summary = appState.activePeriodSummary;
          final hasIncome = summary.income > 0.005;
          final hasInBudgetExpenses = summary.expenses.any(
            (e) => appState.categoryById[e.categoryId]?.inBudget ?? false,
          );
          final showOnboarding =
              !_onboardingDismissed && (!hasIncome || !hasInBudgetExpenses);

          return RefreshIndicator(
            onRefresh: appState.refresh,
            child: Scrollbar(
              controller: _budgetScroll,
              child: ListView(
                controller: _budgetScroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: kCompactPagePaddingWithFab,
                children: [
                  _buildKpiStrip(context, summary, currencyCode),
                  _buildAttentionSection(context, appState, summary),
                  _buildPendingCapturePill(context),
                  if (hasIncome) ...[
                    const SizedBox(height: kCompactSectionGap),
                    _buildCollapsedIncomeBar(
                      context,
                      appState,
                      summary,
                      currencyCode,
                    ),
                  ],
                  if (showOnboarding) ...[
                    const SizedBox(height: kCompactSectionGap),
                    _buildOnboardingChecklist(
                      context,
                      appState,
                      summary,
                      allowDismiss: hasIncome,
                    ),
                  ],
                  const SizedBox(height: kCompactSectionGap),
                  _buildExpensesSection(
                    context,
                    appState,
                    summary,
                    currencyCode,
                  ),
                  const SizedBox(height: kCompactSectionGap),
                  _buildCommitmentsSection(
                    context,
                    appState,
                    summary,
                    currencyCode,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildKpiStrip(
    BuildContext context,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final zb = summary.zeroBased;
    final exp = summary.expenseMetrics;
    final currencySym = AppFormatters.currencyForCode(currencyCode).symbol;

    final rawLeftToSpend = exp.planned - exp.spent;
    final isOverSpent = rawLeftToSpend < -0.005;

    final String headlineLabel;
    final String headlineValue;
    final Color? headlineValueColor;
    final Widget headlineAction;

    if (summary.income <= 0.005) {
      headlineLabel = 'Ready to Assign';
      headlineValue = AppFormatters.formatAmount(0, currencyCode: currencyCode);
      headlineValueColor = theme.colorScheme.onSurfaceVariant;
      headlineAction = _KpiActionPill(
        label: 'Add Income →',
        foreground: theme.colorScheme.onPrimaryContainer,
        background: theme.colorScheme.primaryContainer,
        onTap: () => showIncomeFormSheet(context),
      );
    } else if (zb.isUnderAllocated) {
      headlineLabel = 'Ready to Assign';
      headlineValue = AppFormatters.formatAmount(
        zb.unallocated,
        currencyCode: currencyCode,
      );
      headlineValueColor = theme.colorScheme.primary;
      headlineAction = _KpiActionPill(
        label:
            'Assign ${AppFormatters.formatAmount(zb.unallocated, currencyCode: currencyCode)} →',
        foreground: theme.colorScheme.onPrimaryContainer,
        background: theme.colorScheme.primaryContainer,
        onTap: () => showQuickAssignSheet(context),
      );
    } else if (zb.isOverAllocated) {
      headlineLabel = 'Over-assigned';
      headlineValue = AppFormatters.formatSigned(
        zb.unallocated,
        currencyCode: currencyCode,
      );
      headlineValueColor = fin.negative;
      headlineAction = _KpiActionPill(
        label:
            'Over-assigned ${AppFormatters.formatAmount(zb.unallocated.abs(), currencyCode: currencyCode)}',
        foreground: fin.negative,
        background: fin.negativeContainer,
        onTap: _scrollToExpenses,
      );
    } else {
      headlineLabel = 'Ready to Assign';
      headlineValue = AppFormatters.formatAmount(0, currencyCode: currencyCode);
      headlineValueColor = fin.positive;
      headlineAction = StatusPill(
        label: 'Every $currencySym assigned ✓',
        color: fin.positive,
        backgroundColor: fin.positiveContainer,
      );
    }

    final progressColor = exp.isOverBudget
        ? fin.negative
        : exp.progress >= 0.85
        ? fin.warning
        : theme.colorScheme.primary;

    return CompactKpiStrip(
      headlineLabel: headlineLabel,
      headlineValue: headlineValue,
      headlineValueColor: headlineValueColor,
      headlineAction: headlineAction,
      metrics: [
        CompactKpiMetric(
          label: 'Income',
          value: AppFormatters.formatAmount(
            summary.income,
            currencyCode: currencyCode,
          ),
        ),
        CompactKpiMetric(
          label: 'Spent',
          value: AppFormatters.formatAmount(
            exp.spent,
            currencyCode: currencyCode,
          ),
        ),
        CompactKpiMetric(
          label: 'Left to Spend',
          value: isOverSpent
              ? '-${AppFormatters.formatAmount(rawLeftToSpend.abs(), currencyCode: currencyCode)}'
              : AppFormatters.formatAmount(
                  rawLeftToSpend.clamp(0.0, double.infinity),
                  currencyCode: currencyCode,
                ),
          valueColor: isOverSpent ? fin.negative : fin.positive,
        ),
      ],
      progress: exp.progress,
      progressColor: progressColor,
      expandedContent: _buildZeroBasedBreakdown(context, summary, currencyCode),
    );
  }

  Widget _buildZeroBasedBreakdown(
    BuildContext context,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final zb = summary.zeroBased;
    final debtTotal = zb.plannedDebt + zb.extraDebt;
    final savingsTotal = zb.plannedFunds + zb.extraFunds;

    final debtLabel = zb.extraDebt > 0.005
        ? 'Debt (Min ${AppFormatters.formatCompact(zb.plannedDebt, currencyCode: currencyCode)} + Extra ${AppFormatters.formatCompact(zb.extraDebt, currencyCode: currencyCode)})'
        : 'Debt Minimums';
    final savingsLabel = zb.extraFunds > 0.005
        ? 'Savings (Plan ${AppFormatters.formatCompact(zb.plannedFunds, currencyCode: currencyCode)} + Extra ${AppFormatters.formatCompact(zb.extraFunds, currencyCode: currencyCode)})'
        : 'Savings Plans';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _BreakdownLine(
          label: 'Expenses Planned',
          value: AppFormatters.formatAmount(
            zb.baseCategoryBudget,
            currencyCode: currencyCode,
          ),
        ),
        const SizedBox(height: 5),
        _BreakdownLine(
          label: debtLabel,
          value: AppFormatters.formatAmount(
            debtTotal,
            currencyCode: currencyCode,
          ),
        ),
        const SizedBox(height: 5),
        _BreakdownLine(
          label: savingsLabel,
          value: AppFormatters.formatAmount(
            savingsTotal,
            currencyCode: currencyCode,
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Divider(height: 0.75),
        ),
        _BreakdownLine(
          label: 'Assigned vs Income',
          value:
              '${AppFormatters.formatAmount(zb.plannedTotal, currencyCode: currencyCode)} / ${AppFormatters.formatAmount(zb.income, currencyCode: currencyCode)}',
          bold: true,
        ),
        const SizedBox(height: 5),
        _BreakdownLine(
          label: 'Cash Left in Period',
          value: AppFormatters.formatAmount(
            summary.netCashLeft,
            currencyCode: currencyCode,
          ),
          valueColor: summary.netCashLeft < -0.005
              ? fin.negative
              : theme.colorScheme.primary,
          bold: true,
        ),
      ],
    );
  }

  Widget _buildAttentionSection(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
  ) {
    if (summary.attentionItems.isEmpty) {
      return const SizedBox.shrink();
    }

    final rows = summary.attentionItems.map((item) {
      VoidCallback? onAction;
      if (item.actionType == 'adjust_category' &&
          item.targetCategoryId != null) {
        final cat = appState.categoryById[item.targetCategoryId!];
        if (cat != null) {
          onAction = () => showCategoryFormSheet(context, existing: cat);
        }
      } else if (item.actionType == 'assign') {
        onAction = () => showQuickAssignSheet(context);
      } else if (item.actionType == 'review_budget') {
        onAction = _scrollToExpenses;
      }

      return AttentionPillRow(
        message: item.message,
        actionLabel: item.actionLabel,
        onAction: onAction,
        isError: item.severity == AttentionSeverity.error,
      );
    }).toList();

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: CollapsibleAttentionPill(items: rows),
    );
  }

  Widget _buildPendingCapturePill(BuildContext context) {
    return ValueListenableBuilder<List<DetectedTransaction>>(
      valueListenable: NotificationCaptureService.instance.pendingTransactions,
      builder: (context, pending, _) {
        if (pending.isEmpty) return const SizedBox.shrink();
        final count = pending.length;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: CollapsibleAttentionPill(
            opportunityIcon: Icons.notifications_active_outlined,
            opportunityMessage:
                '$count ${count == 1 ? 'payment' : 'payments'} ready to log',
            opportunityActionLabel: 'Review →',
            onOpportunityTap: () => TabSwitcher.of(context)?.switchTo(1),
          ),
        );
      },
    );
  }

  Widget _buildCollapsedIncomeBar(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final sources = appState.incomeSources;
    final hasCarry = summary.carryIncome > 0.005;
    final count = sources.length;
    final sourceSummary =
        '$count ${count == 1 ? 'source' : 'sources'}${hasCarry ? ' + carry' : ''}';

    return GroupedSurface(
      dividerIndent: 12,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _incomeExpanded = !_incomeExpanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    CategoryIconBadge(
                      icon: Icons.account_balance_wallet_outlined,
                      color: fin.positive,
                      backgroundColor: fin.positiveContainer,
                      size: 28,
                      iconSize: 15,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Income · ${AppFormatters.formatAmount(summary.income, currencyCode: currencyCode)}',
                            style: tabularAmountStyle(
                              theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            sourceSummary,
                            style: compactMutedStyle(context),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add'),
                      onPressed: () => showIncomeFormSheet(context),
                    ),
                    AnimatedRotation(
                      turns: _incomeExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_incomeExpanded) ...[
          if (hasCarry && appState.activePeriodStart != null)
            CompactListRow(
              icon: Icons.forward_to_inbox_rounded,
              iconColor: fin.positive,
              iconBackgroundColor: fin.positiveContainer,
              title: 'Carry-forward',
              subtitle: 'One-time rollover',
              trailingPrimary: AppFormatters.formatAmount(
                summary.carryIncome,
                currencyCode: currencyCode,
              ),
              trailingPrimaryColor: fin.positive,
              onTap: () => showCarryIncomeSheet(
                context,
                currentAmount: summary.carryIncome,
                periodStart: appState.activePeriodStart!,
              ),
            ),
          ...sources.map(
            (src) => CompactListRow(
              icon: Icons.payments_outlined,
              iconColor: fin.positive,
              iconBackgroundColor: fin.positiveContainer,
              title: src.name,
              trailingPrimary: AppFormatters.formatAmount(
                src.amount,
                currencyCode: currencyCode,
              ),
              trailingPrimaryColor: fin.positive,
              onTap: () => showIncomeFormSheet(context, existing: src),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOnboardingChecklist(
    BuildContext context,
    AppState appState,
    PeriodSummary summary, {
    bool allowDismiss = false,
  }) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final hasIncome = summary.income > 0.005;
    final hasExpenses = summary.expenses.any(
      (e) => appState.categoryById[e.categoryId]?.inBudget ?? false,
    );
    final hasSpent = summary.expenseMetrics.spent > 0.005;
    final doneCount =
        (hasIncome ? 1 : 0) + (hasExpenses ? 1 : 0) + (hasSpent ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompactSectionHeader(
          title: 'GET STARTED',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              StatusPill(
                label: '$doneCount of 3 done',
                color: theme.colorScheme.primary,
                backgroundColor: theme.colorScheme.primaryContainer,
              ),
              if (allowDismiss) ...[
                const SizedBox(width: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => setState(() => _onboardingDismissed = true),
                  child: const Text('Dismiss'),
                ),
              ],
            ],
          ),
        ),
        GroupedSurface(
          dividerIndent: 52,
          children: [
            CompactListRow(
              icon: hasIncome
                  ? Icons.check_circle_rounded
                  : Icons.looks_one_outlined,
              iconColor: hasIncome ? fin.positive : theme.colorScheme.primary,
              iconBackgroundColor: hasIncome
                  ? fin.positiveContainer
                  : theme.colorScheme.primaryContainer,
              title: '1. Add your income',
              subtitle: 'Start with salary or monthly cash inflow',
              trailingWidget: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onTap: () => showIncomeFormSheet(context),
            ),
            CompactListRow(
              icon: hasExpenses
                  ? Icons.check_circle_rounded
                  : Icons.looks_two_outlined,
              iconColor: hasExpenses ? fin.positive : theme.colorScheme.primary,
              iconBackgroundColor: hasExpenses
                  ? fin.positiveContainer
                  : theme.colorScheme.primaryContainer,
              title: '2. Set expense limits',
              subtitle: 'Add everyday categories like Food & Transport',
              trailingWidget: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onTap: () => _handleAddCategory(context, summary.income),
            ),
            CompactListRow(
              icon: hasSpent
                  ? Icons.check_circle_rounded
                  : Icons.looks_3_outlined,
              iconColor: hasSpent ? fin.positive : theme.colorScheme.primary,
              iconBackgroundColor: hasSpent
                  ? fin.positiveContainer
                  : theme.colorScheme.primaryContainer,
              title: '3. Log your first spend',
              subtitle: 'Tap here or use + Log anytime',
              trailingWidget: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              onTap: () => _handleQuickLog(context),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildExpensesSection(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;

    final inBudgetExpenses = summary.expenses
        .where((e) => appState.categoryById[e.categoryId]?.inBudget ?? false)
        .toList();

    return Column(
      key: _expensesSectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompactSectionHeader(
          title: 'EXPENSES · ${inBudgetExpenses.length}',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Copy previous period budget',
                icon: const Icon(Icons.copy_all_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: _applyPreviousPeriodTemplate,
              ),
              const SizedBox(width: 4),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add'),
                onPressed: () => _handleAddCategory(context, summary.income),
              ),
            ],
          ),
        ),
        if (inBudgetExpenses.isEmpty)
          GroupedSurface(
            children: [
              CompactEmptyState(
                icon: Icons.shopping_bag_outlined,
                title: 'No expense categories yet',
                message: 'Add spending limits to track what is left each day.',
                action: FilledButton.tonalIcon(
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Add Category'),
                  onPressed: () => _handleAddCategory(context, summary.income),
                ),
              ),
            ],
          )
        else
          GroupedSurface(
            dividerIndent: 54,
            children: inBudgetExpenses.map((item) {
              final cat = appState.categoryById[item.categoryId]!;
              final isOver = item.isOverBudget;
              final isNear = item.isNearLimit;

              final rightPrimary = isOver
                  ? '-${AppFormatters.formatAmount(item.overage, currencyCode: currencyCode)}'
                  : AppFormatters.formatAmount(
                      item.remaining.clamp(0.0, double.infinity),
                      currencyCode: currencyCode,
                    );

              final rightSecondary = isOver
                  ? 'over · ${item.percentUsed}%'
                  : 'left · ${item.percentUsed}%';

              return CompactListRow(
                key: ValueKey('exp-${item.categoryId}'),
                icon: Icons.shopping_bag_outlined,
                iconColor: isOver ? fin.negative : fin.expense,
                iconBackgroundColor: isOver
                    ? fin.negativeContainer
                    : fin.expenseContainer,
                title: item.name,
                subtitle:
                    '${AppFormatters.formatAmount(item.spent, currencyCode: currencyCode)} / ${AppFormatters.formatAmount(item.limit, currencyCode: currencyCode)}',
                trailingPrimary: rightPrimary,
                trailingPrimaryColor: isOver
                    ? fin.negative
                    : theme.colorScheme.onSurface,
                trailingSecondary: rightSecondary,
                trailingSecondaryColor: isOver
                    ? fin.negative
                    : isNear
                    ? fin.warning
                    : null,
                progress: item.progress,
                isOverProgress: isOver,
                isNearProgress: isNear,
                onTap: () => showCategoryActionSheet(
                  context,
                  category: cat,
                  spent: item.spent,
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildCommitmentsSection(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;

    // Active liabilities only (fixes B4 — excludes archived paid-off debts).
    final activeIds = appState.activeLiabilities
        .map((l) => l.id)
        .whereType<int>()
        .toSet();
    final activeDebts = summary.debts
        .where((d) => !d.isArchived && activeIds.contains(d.liabilityId))
        .toList();

    final fundIds = appState.sinkingFunds
        .map((f) => f.id)
        .whereType<int>()
        .toSet();
    final activeSavings = summary.savings
        .where((s) => fundIds.contains(s.fundId))
        .toList();

    final rows = <Widget>[];

    for (final debt in activeDebts) {
      final etaSuffix =
          debt.estimatedMonthsToPayoff != null &&
              debt.estimatedMonthsToPayoff! > 0
          ? ' · ${AppFormatters.formatMonthsEta(debt.estimatedMonthsToPayoff!)}'
          : '';
      rows.add(
        CompactListRow(
          key: ValueKey('liab-${debt.liabilityId}'),
          icon: Icons.credit_card_outlined,
          iconColor: fin.debt,
          iconBackgroundColor: fin.debtContainer,
          title: debt.name,
          titleBadge: debt.isSnowballFocus
              ? StatusPill(
                  label: 'Focus',
                  color: fin.debt,
                  backgroundColor: fin.debtContainer,
                )
              : null,
          subtitle:
              'Min ${AppFormatters.formatAmount(debt.plannedMin, currencyCode: currencyCode)}$etaSuffix',
          trailingPrimary: AppFormatters.formatAmount(
            debt.plannedMin,
            currencyCode: currencyCode,
          ),
          trailingBadge: debt.minMet
              ? StatusPill(
                  label: 'Min met ✓',
                  color: fin.positive,
                  backgroundColor: fin.positiveContainer,
                )
              : (debt.remainingMin > 0.005
                    ? StatusPill(
                        label:
                            '${AppFormatters.formatCompact(debt.remainingMin, currencyCode: currencyCode)} due',
                        color: fin.warning,
                        backgroundColor: fin.warningContainer,
                      )
                    : null),
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onTap: () => TabSwitcher.of(context)?.switchTo(3),
        ),
      );
    }

    for (final fund in activeSavings) {
      final etaSuffix = fund.estimatedMonthsToGoal != null
          ? ' · ${AppFormatters.formatMonthsEta(fund.estimatedMonthsToGoal!)}'
          : '';
      rows.add(
        CompactListRow(
          key: ValueKey('fund-${fund.fundId}'),
          icon: Icons.savings_outlined,
          iconColor: fin.savings,
          iconBackgroundColor: fin.savingsContainer,
          title: fund.name,
          subtitle:
              'Plan ${AppFormatters.formatAmount(fund.effectiveMonthlyPlan, currencyCode: currencyCode)}$etaSuffix',
          trailingPrimary: AppFormatters.formatAmount(
            fund.effectiveMonthlyPlan,
            currencyCode: currencyCode,
          ),
          trailingBadge: _savingsPaceBadge(context, fund, currencyCode),
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onTap: () => TabSwitcher.of(context)?.switchTo(2),
        ),
      );
    }

    if (rows.isEmpty) {
      rows.addAll([
        CompactListRow(
          icon: Icons.credit_card_outlined,
          iconColor: fin.debt,
          iconBackgroundColor: fin.debtContainer,
          title: 'Liabilities',
          subtitle: 'No active debts · Tap to manage',
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onTap: () => TabSwitcher.of(context)?.switchTo(3),
        ),
        CompactListRow(
          icon: Icons.savings_outlined,
          iconColor: fin.savings,
          iconBackgroundColor: fin.savingsContainer,
          title: 'Savings Funds',
          subtitle: 'No savings goals yet · Tap to add',
          trailingWidget: Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          onTap: () => TabSwitcher.of(context)?.switchTo(2),
        ),
      ]);
    }

    final totalCount = activeDebts.length + activeSavings.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompactSectionHeader(
          title: totalCount > 0
              ? 'COMMITMENTS · $totalCount'
              : 'COMMITMENTS',
          subtitle: totalCount > 0 ? 'Active liabilities & savings' : null,
        ),
        GroupedSurface(dividerIndent: 54, children: rows),
      ],
    );
  }

  Widget? _savingsPaceBadge(
    BuildContext context,
    SavingsFundSummary fund,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    switch (fund.paceStatus) {
      case SavingsPaceStatus.reached:
        return StatusPill(
          label: 'Reached ✓',
          color: fin.positive,
          backgroundColor: fin.positiveContainer,
        );
      case SavingsPaceStatus.ahead:
        return StatusPill(
          label:
              '+${AppFormatters.formatCompact(fund.aheadBy, currencyCode: currencyCode)}',
          color: fin.positive,
          backgroundColor: fin.positiveContainer,
        );
      case SavingsPaceStatus.onPace:
        return StatusPill(
          label: 'On pace ✓',
          color: fin.positive,
          backgroundColor: fin.positiveContainer,
        );
      case SavingsPaceStatus.behind:
        return StatusPill(
          label:
              '${AppFormatters.formatCompact(fund.remainingPlanThisPeriod, currencyCode: currencyCode)} left',
          color: theme.colorScheme.onSurfaceVariant,
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
        );
      case SavingsPaceStatus.noPlan:
        return null;
    }
  }
}

class _KpiActionPill extends StatelessWidget {
  final String label;
  final Color foreground;
  final Color background;
  final VoidCallback onTap;

  const _KpiActionPill({
    required this.label,
    required this.foreground,
    required this.background,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 176, minHeight: 44),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: Center(
              widthFactor: 1.0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: tabularAmountStyle(
                      Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BreakdownLine extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  const _BreakdownLine({
    required this.label,
    required this.value,
    this.valueColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: bold
                ? theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  )
                : compactMutedStyle(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              style: tabularAmountStyle(
                theme.textTheme.bodySmall?.copyWith(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                  color: valueColor ?? theme.colorScheme.onSurface,
                ),
              ),
              maxLines: 1,
            ),
          ),
        ),
      ],
    );
  }
}
