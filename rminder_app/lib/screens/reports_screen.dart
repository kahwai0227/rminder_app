import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../db/rminder_database.dart';
import '../main.dart' show TabSwitcher;
import '../providers/app_state.dart';
import '../services/period_service.dart';
import '../services/period_summary_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/logger.dart';
import '../utils/ui_intents.dart';
import '../widgets/charts.dart';
import '../widgets/compact_cards.dart';
import '../widgets/sheets/report_edit_sheets.dart';
import 'notification_capture_screen.dart';
import 'user_guide.dart' show showUserGuide;

enum _ReportSegment { spending, savings, debt, trends }

class ReportingPage extends StatefulWidget {
  const ReportingPage({super.key});

  @override
  State<ReportingPage> createState() => _ReportingPageState();
}

class _ReportingPageState extends State<ReportingPage> {
  final ScrollController _scrollController = ScrollController();
  DateTime? _selectedPeriodStart;
  _ReportSegment _segment = _ReportSegment.spending;
  bool _showAllSpending = false;
  bool _sliceSheetOpen = false;

  @override
  void initState() {
    super.initState();
    UiIntents.closePeriodEvent.addListener(_handleClosePeriodIntent);
  }

  @override
  void dispose() {
    UiIntents.closePeriodEvent.removeListener(_handleClosePeriodIntent);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleClosePeriodIntent() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await PeriodService.closeActivePeriod(context);
    });
  }

  DateTime _resolveSelectedPeriod(List<DateTime> allowedPeriods) {
    if (allowedPeriods.isEmpty) {
      return AppFormatters.dateOnly(DateTime.now());
    }
    if (_selectedPeriodStart != null) {
      for (final p in allowedPeriods) {
        if (AppFormatters.sameDay(p, _selectedPeriodStart!)) {
          return p;
        }
      }
    }
    return allowedPeriods.first;
  }

  void _selectPeriod(DateTime periodStart) {
    setState(() {
      _selectedPeriodStart = AppFormatters.dateOnly(periodStart);
      _showAllSpending = false;
    });
  }

  Future<void> _openJumpToPeriod(
    AppState appState,
    List<DateTime> allowedPeriods,
    DateTime selectedStart,
  ) async {
    if (allowedPeriods.isEmpty) return;
    final chosen = await showJumpToPeriodSheet(
      context,
      periods: allowedPeriods,
      selectedStart: selectedStart,
      labelFor: (p) {
        final s = appState.summaryForPeriod(p);
        return AppFormatters.formatPeriodRange(
          s.periodStart,
          s.periodEndInclusive,
        );
      },
      isClosedFor: appState.isPeriodClosed,
    );
    if (chosen != null && mounted) {
      _selectPeriod(chosen);
    }
  }

  Future<void> _openSliceDetails(
    CategoryBreakdown data,
    String currencyCode,
  ) async {
    if (_sliceSheetOpen) return;
    _sliceSheetOpen = true;
    try {
      await showCategorySliceDetailSheet(
        context,
        data,
        currencyCode: currencyCode,
      );
    } finally {
      _sliceSheetOpen = false;
    }
  }

  Future<void> _reopenPeriodFlow(
    DateTime periodStart,
    String periodLabel,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Reopen period?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reopen $periodLabel?'),
            const SizedBox(height: 10),
            const Text('• Removes closed status and period snapshots'),
            const Text('• Clears carryover entries for the transition'),
            const Text('• Keeps all recorded transactions intact'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Reopen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final reopened = await RMinderDatabase.instance.reopenClosedPeriod(
        periodStart,
      );
      if (!reopened) {
        if (mounted) {
          showUndoSnackBar(context, message: 'Period was not closed.');
        }
        return;
      }
      await RMinderDatabase.instance.setActivePeriodStart(periodStart);
      if (!mounted) return;
      await context.read<AppState>().refresh();
      if (!mounted) return;
      _selectPeriod(periodStart);
      showUndoSnackBar(context, message: 'Reopened $periodLabel.');
    } catch (e, st) {
      logError(e, st);
      if (mounted) {
        showUndoSnackBar(context, message: 'Failed to reopen period.');
      }
    }
  }

  Future<void> _handleOverflowAction(
    String value,
    PeriodSummary summary,
    String periodLabel,
  ) async {
    switch (value) {
      case 'settings':
        await showSettingsSheet(context);
        break;
      case 'auto_capture':
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const NotificationCaptureScreen()),
        );
        break;
      case 'close':
        await PeriodService.closeActivePeriod(context);
        break;
      case 'edit_budget':
        await showEditPeriodBudgetSheet(
          context,
          periodStart: summary.periodStart,
          periodLabel: periodLabel,
        );
        break;
      case 'edit_income':
        await showEditPeriodIncomeSheet(
          context,
          periodStart: summary.periodStart,
          periodLabel: periodLabel,
        );
        break;
      case 'reopen':
        await _reopenPeriodFlow(summary.periodStart, periodLabel);
        break;
      case 'notif_enable':
        await enableNotificationsFlow(context);
        break;
      case 'backup_export':
        await createLocalBackupFlow(context);
        break;
      case 'backup_restore_latest':
        await restoreLatestBackupFlow(context);
        break;
      case 'guide':
        await showUserGuide(context);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final slice = context
        .select<
          AppState,
          ({bool isLoading, int dataVersion, String currencyCode})
        >(
          (s) => (
            isLoading: s.isLoading,
            dataVersion: s.dataVersion,
            currencyCode: s.currencyCode,
          ),
        );

    final appState = context.read<AppState>();
    if (slice.isLoading && slice.dataVersion == 0) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final allowedPeriods = appState.allowedPeriods;
    final selectedStart = _resolveSelectedPeriod(allowedPeriods);
    final summary = appState.summaryForPeriod(selectedStart);
    final currencyCode = slice.currencyCode;
    final periodLabel = AppFormatters.formatPeriodRange(
      summary.periodStart,
      summary.periodEndInclusive,
    );

    final currentIdx = allowedPeriods.indexWhere(
      (d) => AppFormatters.sameDay(d, selectedStart),
    );
    final canGoPrev =
        currentIdx != -1 && currentIdx < allowedPeriods.length - 1;
    final canGoNext = currentIdx > 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Report'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) => _handleOverflowAction(v, summary, periodLabel),
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'settings',
                child: ListTile(
                  leading: Icon(Icons.palette_outlined),
                  title: Text('Appearance & Currency'),
                ),
              ),
              const PopupMenuItem(
                value: 'auto_capture',
                child: ListTile(
                  leading: Icon(Icons.notifications_active_outlined),
                  title: Text('Auto-capture (TnG / Bank)'),
                ),
              ),
              const PopupMenuItem(
                value: 'close',
                child: ListTile(
                  leading: Icon(Icons.task_alt),
                  title: Text('Close period'),
                ),
              ),
              if (summary.isClosed) ...[
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'edit_budget',
                  child: ListTile(
                    leading: Icon(Icons.tune_rounded),
                    title: Text('Edit period budget'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'edit_income',
                  child: ListTile(
                    leading: Icon(Icons.payments_outlined),
                    title: Text('Edit period income'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'reopen',
                  child: ListTile(
                    leading: Icon(Icons.lock_open_rounded),
                    title: Text('Reopen period'),
                  ),
                ),
              ],
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'notif_enable',
                child: ListTile(
                  leading: Icon(Icons.notifications_outlined),
                  title: Text('Enable notifications'),
                ),
              ),
              const PopupMenuItem(
                value: 'backup_export',
                child: ListTile(
                  leading: Icon(Icons.file_download_outlined),
                  title: Text('Create local backup'),
                ),
              ),
              const PopupMenuItem(
                value: 'backup_restore_latest',
                child: ListTile(
                  leading: Icon(Icons.restore_rounded),
                  title: Text('Restore latest backup'),
                ),
              ),
              const PopupMenuItem(
                value: 'guide',
                child: ListTile(
                  leading: Icon(Icons.help_outline_rounded),
                  title: Text('User guide'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Scrollbar(
        controller: _scrollController,
        child: ListView(
          controller: _scrollController,
          padding: kCompactPagePadding,
          children: [
            PeriodSwitcherBar(
              label: periodLabel,
              isClosed: summary.isClosed,
              onPrevious: canGoPrev
                  ? () => _selectPeriod(allowedPeriods[currentIdx + 1])
                  : null,
              onNext: canGoNext
                  ? () => _selectPeriod(allowedPeriods[currentIdx - 1])
                  : null,
              onTapPeriod: () =>
                  _openJumpToPeriod(appState, allowedPeriods, selectedStart),
            ),
            const SizedBox(height: kCompactSectionGap),
            _buildCashflowKpiStrip(context, summary, currencyCode),
            if (summary.attentionItems.isNotEmpty) ...[
              const SizedBox(height: kCompactSectionGap),
              _buildAttentionPill(context, summary, periodLabel),
            ],
            const SizedBox(height: kCompactSectionGap),
            CompactSegmentedBar<_ReportSegment>(
              selected: _segment,
              segments: const [
                CompactSegment(
                  value: _ReportSegment.spending,
                  label: 'Spending',
                ),
                CompactSegment(value: _ReportSegment.savings, label: 'Savings'),
                CompactSegment(value: _ReportSegment.debt, label: 'Debt'),
                CompactSegment(value: _ReportSegment.trends, label: 'Trends'),
              ],
              onChanged: (seg) => setState(() => _segment = seg),
            ),
            const SizedBox(height: kCompactSectionGap),
            ..._buildActiveSegmentWidgets(
              context,
              appState,
              summary,
              selectedStart,
              currencyCode,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCashflowKpiStrip(
    BuildContext context,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final hasIncome = summary.income > 0.005;

    final savingsPct = summary.ratios.savingsRatePct;
    final debtPct = summary.ratios.debtRatePct;
    final expensePct = summary.ratios.expenseRatePct;

    Widget? deltaPill;
    final delta = summary.spendDeltaPctVsPrevious;
    if (delta != null) {
      if (delta <= -0.5) {
        deltaPill = StatusPill(
          label: 'Spend ↓${delta.abs().round()}% vs prev',
          color: fin.positive,
          backgroundColor: fin.positiveContainer,
        );
      } else if (delta >= 0.5) {
        deltaPill = StatusPill(
          label: 'Spend ↑${delta.round()}% vs prev',
          color: fin.warning,
          backgroundColor: fin.warningContainer,
        );
      } else {
        deltaPill = StatusPill(
          label: 'Spend flat vs prev',
          color: theme.colorScheme.onSurfaceVariant,
          backgroundColor: theme.colorScheme.surfaceContainer,
        );
      }
    }

    String fmt(double v) =>
        AppFormatters.formatAmount(v, currencyCode: currencyCode);

    return CompactKpiStrip(
      headlineLabel: summary.isClosed ? 'Closed Period' : 'Cashflow Ratios',
      headlineAction: deltaPill,
      headlineSubtext: deltaPill == null
          ? 'Cash left ${fmt(summary.netCashLeft)}'
          : null,
      metrics: [
        CompactKpiMetric(
          label: 'Savings Rate',
          value: hasIncome ? '${savingsPct.toStringAsFixed(1)}%' : '—',
          valueColor: !hasIncome
              ? null
              : savingsPct >= 20
              ? fin.positive
              : savingsPct >= 10
              ? fin.savings
              : null,
        ),
        CompactKpiMetric(
          label: 'Debt %',
          value: hasIncome ? '${debtPct.toStringAsFixed(1)}%' : '—',
          valueColor: !hasIncome
              ? null
              : debtPct > 35
              ? fin.warning
              : fin.debt,
        ),
        CompactKpiMetric(
          label: 'Expenses %',
          value: hasIncome ? '${expensePct.toStringAsFixed(1)}%' : '—',
          valueColor: !hasIncome
              ? null
              : expensePct > 80
              ? fin.warning
              : null,
        ),
      ],
      stackedSegments: hasIncome
          ? [
              StackedBarSegment(
                fraction: (savingsPct / 100).clamp(0.0, 1.0),
                color: fin.savings,
              ),
              StackedBarSegment(
                fraction: (debtPct / 100).clamp(0.0, 1.0),
                color: fin.debt,
              ),
              StackedBarSegment(
                fraction: (expensePct / 100).clamp(0.0, 1.0),
                color: theme.colorScheme.primary,
              ),
            ]
          : null,
      expandedContent: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _kpiBreakdownRow(
            context,
            label: summary.carryIncome > 0.01
                ? 'Income (incl. carry ${fmt(summary.carryIncome)})'
                : 'Income',
            value: fmt(summary.income),
          ),
          const SizedBox(height: 5),
          _kpiBreakdownRow(
            context,
            label: 'Assigned',
            value: fmt(summary.zeroBased.plannedTotal),
          ),
          const SizedBox(height: 5),
          _kpiBreakdownRow(
            context,
            label: 'Unallocated',
            value: fmt(summary.zeroBased.unallocated),
            valueColor: summary.zeroBased.isOverAllocated
                ? fin.negative
                : summary.zeroBased.isBalanced
                ? fin.positive
                : theme.colorScheme.primary,
          ),
          const SizedBox(height: 5),
          _kpiBreakdownRow(
            context,
            label: 'Cash Left',
            value: fmt(summary.netCashLeft),
            valueColor: summary.netCashLeft < -0.01
                ? fin.negative
                : fin.positive,
          ),
        ],
      ),
    );
  }

  Widget _kpiBreakdownRow(
    BuildContext context, {
    required String label,
    required String value,
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: compactMutedStyle(context),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: tabularAmountStyle(
            theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor ?? theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAttentionPill(
    BuildContext context,
    PeriodSummary summary,
    String periodLabel,
  ) {
    final rows = summary.attentionItems.map((item) {
      return AttentionPillRow(
        message: item.message,
        actionLabel: summary.isClosed ? 'Edit' : item.actionLabel,
        isError: item.severity == AttentionSeverity.error,
        onAction: () {
          if (summary.isClosed) {
            showEditPeriodBudgetSheet(
              context,
              periodStart: summary.periodStart,
              periodLabel: periodLabel,
            );
          } else {
            TabSwitcher.of(context)?.switchTo(0);
          }
        },
      );
    }).toList();

    return CollapsibleAttentionPill(items: rows);
  }

  List<Widget> _buildActiveSegmentWidgets(
    BuildContext context,
    AppState appState,
    PeriodSummary summary,
    DateTime selectedStart,
    String currencyCode,
  ) {
    switch (_segment) {
      case _ReportSegment.spending:
        return _buildSpendingSegment(context, summary, currencyCode);
      case _ReportSegment.savings:
        return _buildSavingsSegment(context, summary, currencyCode);
      case _ReportSegment.debt:
        return _buildDebtSegment(context, summary, currencyCode);
      case _ReportSegment.trends:
        return _buildTrendsSegment(
          context,
          appState,
          selectedStart,
          currencyCode,
        );
    }
  }

  List<Widget> _buildSpendingSegment(
    BuildContext context,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final expenses = summary.expenses;
    const maxDefaultRows = 5;
    final hasOverflow = expenses.length > maxDefaultRows;
    final visibleExpenses = (hasOverflow && !_showAllSpending)
        ? expenses.take(maxDefaultRows).toList()
        : expenses;

    String fmt(double v) =>
        AppFormatters.formatAmount(v, currencyCode: currencyCode);

    return [
      const CompactSectionHeader(
        title: 'Budget Allocation',
        subtitle: 'Tap any slice to inspect real spend',
      ),
      CompactSectionCard(
        child: BudgetAllocationChart(
          breakdown: summary.allocationBreakdown,
          unallocatedAmount: summary.zeroBased.unallocated > 0
              ? summary.zeroBased.unallocated
              : 0.0,
          compactHorizontal: true,
          currencyCode: currencyCode,
          onSliceTap: (data) => _openSliceDetails(data, currencyCode),
        ),
      ),
      CompactSectionHeader(
        title: 'Top Spending',
        subtitle: expenses.isEmpty
            ? null
            : 'Over-budget first · ${expenses.length} ${expenses.length == 1 ? 'category' : 'categories'}',
        trailing: hasOverflow
            ? TextButton(
                onPressed: () =>
                    setState(() => _showAllSpending = !_showAllSpending),
                child: Text(
                  _showAllSpending ? 'Show top 5' : 'Show all (${expenses.length})',
                ),
              )
            : null,
      ),
      if (expenses.isEmpty)
        const CompactSectionCard(
          child: CompactEmptyState(
            icon: Icons.pie_chart_outline_rounded,
            title: 'No spending categories yet',
            message: 'Add a budget category to unlock spending insights.',
          ),
        )
      else
        GroupedSurface(
          dividerIndent: 12,
          children: visibleExpenses.map((e) {
            final trailingText = e.isOverBudget
                ? '-${fmt(e.overage)} over'
                : '${fmt(e.remaining)} left';
            return CompactListRow(
              title: e.name,
              subtitle: '${fmt(e.spent)} / ${fmt(e.limit)}',
              trailingPrimary: trailingText,
              trailingPrimaryColor: e.isOverBudget
                  ? fin.negative
                  : theme.colorScheme.onSurface,
              trailingSecondary: '${e.percentUsed}%',
              trailingSecondaryColor: e.isOverBudget
                  ? fin.negative
                  : e.isNearLimit
                  ? fin.warning
                  : null,
              progress: e.progress,
              isOverProgress: e.isOverBudget,
              isNearProgress: e.isNearLimit,
              onTap: () => _openSliceDetails(
                CategoryBreakdown(
                  name: e.name,
                  spent: e.spent,
                  limit: e.limit,
                  categoryId: e.categoryId,
                ),
                currencyCode,
              ),
            );
          }).toList(),
        ),
    ];
  }

  List<Widget> _buildSavingsSegment(
    BuildContext context,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final funds = summary.savings;

    String fmt(double v) =>
        AppFormatters.formatAmount(v, currencyCode: currencyCode);

    return [
      CompactSectionHeader(
        title: 'Savings Contributions',
        subtitle: summary.isClosed
            ? 'Period snapshot · Total ${fmt(summary.totalSavingsContributed)}'
            : 'This period · Total ${fmt(summary.totalSavingsContributed)}',
      ),
      if (funds.isEmpty)
        const CompactSectionCard(
          child: CompactEmptyState(
            icon: Icons.savings_outlined,
            title: 'No savings funds in this period',
            message: 'Track sinking funds in the Savings tab to see progress here.',
          ),
        )
      else
        GroupedSurface(
          children: funds.map((f) {
            final delta = f.contributedThisPeriod - f.effectiveMonthlyPlan;
            final String subtitle;
            final double barProgress;

            if (summary.isClosed) {
              subtitle =
                  'Plan ${fmt(f.monthlyPlan)} · Paid ${fmt(f.contributedThisPeriod)}';
              barProgress = f.monthlyPlan > 0.005
                  ? (f.contributedThisPeriod / f.monthlyPlan).clamp(0.0, 1.0)
                  : (f.contributedThisPeriod > 0 ? 1.0 : 0.0);
            } else {
              final eta = f.estimatedMonthsToGoal;
              final etaPart = eta != null
                  ? ' · ${AppFormatters.formatMonthsEta(eta)}'
                  : '';
              subtitle =
                  '${fmt(f.balance)} / ${fmt(f.targetAmount)}$etaPart';
              barProgress = f.progress;
            }

            final StatusPill badge;
            switch (f.paceStatus) {
              case SavingsPaceStatus.reached:
                badge = StatusPill(
                  label: 'Reached ✓',
                  color: fin.positive,
                  backgroundColor: fin.positiveContainer,
                );
                break;
              case SavingsPaceStatus.ahead:
                badge = StatusPill(
                  label: AppFormatters.formatSigned(
                    delta,
                    currencyCode: currencyCode,
                    forcePlus: true,
                  ),
                  color: fin.positive,
                  backgroundColor: fin.positiveContainer,
                );
                break;
              case SavingsPaceStatus.onPace:
                badge = StatusPill(
                  label: 'On pace ✓',
                  color: fin.positive,
                  backgroundColor: fin.positiveContainer,
                );
                break;
              case SavingsPaceStatus.behind:
                badge = StatusPill(
                  label: summary.isClosed
                      ? AppFormatters.formatSigned(
                          delta,
                          currencyCode: currencyCode,
                        )
                      : '${fmt(f.remainingPlanThisPeriod)} left',
                  color: summary.isClosed
                      ? fin.warning
                      : theme.colorScheme.onSurfaceVariant,
                  backgroundColor: summary.isClosed
                      ? fin.warningContainer
                      : theme.colorScheme.surfaceContainer,
                );
                break;
              case SavingsPaceStatus.noPlan:
                badge = StatusPill(
                  label: 'No plan',
                  color: theme.colorScheme.onSurfaceVariant,
                  backgroundColor: theme.colorScheme.surfaceContainer,
                );
                break;
            }

            return CompactListRow(
              icon: Icons.savings_outlined,
              iconColor: fin.savings,
              iconBackgroundColor: fin.savingsContainer,
              title: f.name,
              subtitle: subtitle,
              trailingPrimary: fmt(f.contributedThisPeriod),
              trailingBadge: badge,
              progress: barProgress,
              progressColor: fin.savings,
            );
          }).toList(),
        ),
    ];
  }

  List<Widget> _buildDebtSegment(
    BuildContext context,
    PeriodSummary summary,
    String currencyCode,
  ) {
    final fin = context.financeColors;
    final debts = summary.debts;

    String fmt(double v) =>
        AppFormatters.formatAmount(v, currencyCode: currencyCode);

    return [
      CompactSectionHeader(
        title: 'Debt Payments',
        subtitle: summary.isClosed
            ? 'Period snapshot · Total ${fmt(summary.totalDebtPaid)}'
            : 'This period · Total ${fmt(summary.totalDebtPaid)}',
      ),
      if (debts.isEmpty)
        CompactSectionCard(
          child: CompactEmptyState(
            icon: Icons.verified_outlined,
            accentColor: fin.positive,
            title: 'No debt payments in this period',
            message: 'Liabilities tracked in this period will appear here.',
          ),
        )
      else
        GroupedSurface(
          children: debts.map((d) {
            final StatusPill badge;
            if (d.extraPaid > 0.01) {
              badge = StatusPill(
                label:
                    '+${AppFormatters.formatAmount(d.extraPaid, currencyCode: currencyCode)}',
                color: fin.positive,
                backgroundColor: fin.positiveContainer,
              );
            } else if (d.minMet) {
              badge = StatusPill(
                label: 'Min met ✓',
                color: fin.positive,
                backgroundColor: fin.positiveContainer,
              );
            } else {
              badge = StatusPill(
                label: '${fmt(d.remainingMin)} due',
                color: fin.warning,
                backgroundColor: fin.warningContainer,
              );
            }

            return CompactListRow(
              icon: Icons.credit_card_outlined,
              iconColor: fin.debt,
              iconBackgroundColor: fin.debtContainer,
              title: d.name,
              titleBadge: (!summary.isClosed && d.isSnowballFocus)
                  ? StatusPill(
                      label: 'Focus',
                      color: fin.debt,
                      backgroundColor: fin.debtContainer,
                    )
                  : null,
              subtitle: 'Min ${fmt(d.plannedMin)} · Paid ${fmt(d.paidThisPeriod)}',
              trailingPrimary: fmt(d.paidThisPeriod),
              trailingBadge: badge,
              progress: d.minProgress,
              progressColor: d.minMet ? fin.positive : fin.debt,
            );
          }).toList(),
        ),
    ];
  }

  List<Widget> _buildTrendsSegment(
    BuildContext context,
    AppState appState,
    DateTime selectedStart,
    String currencyCode,
  ) {
    final fin = context.financeColors;
    final trendPoints = appState.periodTrendHistory(
      selectedStart: selectedStart,
      maxPeriods: 10,
    );

    if (trendPoints.length < 2) {
      return const [
        CompactSectionHeader(
          title: 'Period Comparison',
          subtitle: 'Spending, debt & savings over time',
        ),
        CompactSectionCard(
          child: CompactEmptyState(
            icon: Icons.show_chart_rounded,
            title: 'Trends unlock after closing periods',
            message:
                'Close your current period from the menu to compare spending, debt, and savings over time.',
          ),
        ),
      ];
    }

    final curr = trendPoints.last;
    final prev = trendPoints[trendPoints.length - 2];
    final spendDiff = curr.spending - prev.spending;
    final debtDiff = curr.debtPaid - prev.debtPaid;
    final savingsDiff = curr.savingsContributed - prev.savingsContributed;

    String fmtSigned(double v) => AppFormatters.formatSigned(
      v,
      currencyCode: currencyCode,
      forcePlus: true,
    );

    return [
      const CompactSectionHeader(
        title: 'Period Comparison',
        subtitle: 'Spending, debt & savings across periods',
      ),
      CompactSectionCard(
        child: RepaintBoundary(
          child: PeriodComparisonLineChart(
            points: trendPoints,
            currencyCode: currencyCode,
          ),
        ),
      ),
      const CompactSectionHeader(
        title: 'Change vs Previous Period',
        subtitle: 'Comparing the latest two periods',
      ),
      GroupedSurface(
        dividerIndent: 12,
        children: [
          CompactListRow(
            title: 'Expenses',
            subtitle:
                '${AppFormatters.formatAmount(prev.spending, currencyCode: currencyCode)} → ${AppFormatters.formatAmount(curr.spending, currencyCode: currencyCode)}',
            trailingPrimary: fmtSigned(spendDiff),
            trailingPrimaryColor: spendDiff <= 0.01 ? fin.positive : fin.warning,
          ),
          CompactListRow(
            title: 'Savings',
            subtitle:
                '${AppFormatters.formatAmount(prev.savingsContributed, currencyCode: currencyCode)} → ${AppFormatters.formatAmount(curr.savingsContributed, currencyCode: currencyCode)}',
            trailingPrimary: fmtSigned(savingsDiff),
            trailingPrimaryColor: savingsDiff >= -0.01
                ? fin.positive
                : fin.warning,
          ),
          CompactListRow(
            title: 'Debt Paid',
            subtitle:
                '${AppFormatters.formatAmount(prev.debtPaid, currencyCode: currencyCode)} → ${AppFormatters.formatAmount(curr.debtPaid, currencyCode: currencyCode)}',
            trailingPrimary: fmtSigned(debtDiff),
            trailingPrimaryColor: fin.debt,
          ),
        ],
      ),
    ];
  }
}
