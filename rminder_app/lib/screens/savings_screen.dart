import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../main.dart' show buildGlobalAppBarActions;
import '../models/models.dart' as models;
import '../providers/app_state.dart';
import '../services/period_summary_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/compact_cards.dart';
import '../widgets/sheets/savings_sheets.dart';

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

  @override
  Widget build(BuildContext context) {
    final slice = context
        .select<
          AppState,
          ({
            List<models.SinkingFund> funds,
            PeriodSummary summary,
            String currencyCode,
          })
        >(
          (s) => (
            funds: s.sinkingFunds,
            summary: s.activePeriodSummary,
            currencyCode: s.currencyCode,
          ),
        );

    final funds = slice.funds;
    final savingsSummaries = slice.summary.savings;
    final currencyCode = slice.currencyCode;
    final theme = Theme.of(context);
    final fin = context.financeColors;

    final fundById = <int, models.SinkingFund>{
      for (final f in funds)
        if (f.id != null) f.id!: f,
    };

    final totalSaved = savingsSummaries.fold<double>(
      0.0,
      (sum, f) => sum + f.balance,
    );
    final totalTarget = savingsSummaries.fold<double>(
      0.0,
      (sum, f) => sum + f.targetAmount,
    );
    final totalEffectivePlan = savingsSummaries.fold<double>(
      0.0,
      (sum, f) => sum + f.effectiveMonthlyPlan,
    );
    final totalMonthlyPlan = savingsSummaries.fold<double>(
      0.0,
      (sum, f) => sum + f.monthlyPlan,
    );
    final totalContributed = slice.summary.totalSavingsContributed;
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
        child: ListView(
          controller: _scroll,
          padding: kCompactPagePadding,
          children: [
            if (savingsSummaries.isNotEmpty) ...[
              CompactKpiStrip(
                headlineLabel: 'Total Saved',
                headlineValue: AppFormatters.formatAmount(
                  totalSaved,
                  currencyCode: currencyCode,
                ),
                headlineAction: StatusPill(
                  label: '$overallPct% funded',
                  color: overallPct >= 100 ? fin.positive : fin.savings,
                  backgroundColor: overallPct >= 100
                      ? fin.positiveContainer
                      : fin.savingsContainer,
                ),
                metrics: [
                  CompactKpiMetric(
                    label: 'Target',
                    value: AppFormatters.formatAmount(
                      totalTarget,
                      currencyCode: currencyCode,
                      decimals: 0,
                    ),
                  ),
                  CompactKpiMetric(
                    label: 'This Period',
                    value: AppFormatters.formatAmount(
                      totalContributed,
                      currencyCode: currencyCode,
                      decimals: 0,
                    ),
                    valueColor:
                        totalEffectivePlan > 0.005 &&
                            totalContributed >= totalEffectivePlan - 0.01
                        ? fin.positive
                        : null,
                  ),
                  CompactKpiMetric(
                    label: 'Monthly Plan',
                    value: AppFormatters.formatAmount(
                      totalMonthlyPlan,
                      currencyCode: currencyCode,
                      decimals: 0,
                    ),
                  ),
                ],
                progress: overallProgress,
                progressColor: overallPct >= 100 ? fin.positive : fin.savings,
              ),
              const SizedBox(height: kCompactSectionGap),
            ],
            CompactSectionHeader(
              title: 'Savings Funds',
              subtitle:
                  '${savingsSummaries.length} ${savingsSummaries.length == 1 ? 'fund' : 'funds'} active',
              trailing: TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
                onPressed: () => showFundFormSheet(context),
              ),
            ),
            if (savingsSummaries.isEmpty)
              CompactEmptyState(
                icon: Icons.savings_outlined,
                accentColor: fin.savings,
                title: 'No savings funds yet',
                message:
                    'Create a sinking fund for emergencies, travel, or upcoming big purchases.',
                action: FilledButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create your first fund'),
                  onPressed: () => showFundFormSheet(context),
                ),
              )
            else
              GroupedSurface(
                children: [
                  for (final item in savingsSummaries)
                    _buildFundRow(
                      context,
                      theme: theme,
                      fin: fin,
                      item: item,
                      fund: fundById[item.fundId],
                      currencyCode: currencyCode,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFundRow(
    BuildContext context, {
    required ThemeData theme,
    required FinanceColors fin,
    required SavingsFundSummary item,
    required models.SinkingFund? fund,
    required String currencyCode,
  }) {
    final goalReached = item.paceStatus == SavingsPaceStatus.reached;
    final savedCompact = AppFormatters.formatAmount(
      item.balance,
      currencyCode: currencyCode,
      decimals: 0,
    );
    final targetCompact = AppFormatters.formatAmount(
      item.targetAmount,
      currencyCode: currencyCode,
      decimals: 0,
    );

    final String subtitle;
    if (goalReached) {
      subtitle = '$savedCompact / $targetCompact · Goal reached';
    } else if (item.estimatedMonthsToGoal != null) {
      subtitle =
          '$savedCompact / $targetCompact · ${AppFormatters.formatMonthsEta(item.estimatedMonthsToGoal!)}';
    } else {
      subtitle = '$savedCompact / $targetCompact · ${(item.progress * 100).round()}%';
    }

    final Widget? milestoneTag =
        (!goalReached && item.milestoneLabel != null)
        ? StatusPill(
            label: item.milestoneLabel!,
            color: fin.positive,
            backgroundColor: fin.positiveContainer,
          )
        : null;

    final Widget pacePill = _buildPacePill(
      theme: theme,
      fin: fin,
      item: item,
      currencyCode: currencyCode,
    );

    return CompactListRow(
      icon: goalReached ? Icons.emoji_events_outlined : Icons.savings_outlined,
      iconColor: goalReached ? fin.positive : fin.savings,
      iconBackgroundColor: goalReached
          ? fin.positiveContainer
          : fin.savingsContainer,
      title: item.name,
      titleBadge: milestoneTag,
      subtitle: subtitle,
      trailingPrimary: AppFormatters.formatAmount(
        item.balance,
        currencyCode: currencyCode,
      ),
      trailingBadge: pacePill,
      progress: item.progress,
      progressColor: goalReached ? fin.positive : fin.savings,
      onTap: fund == null
          ? null
          : () => showFundActionSheet(context, fund: fund, summary: item),
    );
  }

  Widget _buildPacePill({
    required ThemeData theme,
    required FinanceColors fin,
    required SavingsFundSummary item,
    required String currencyCode,
  }) {
    switch (item.paceStatus) {
      case SavingsPaceStatus.reached:
        return StatusPill(
          label: 'Goal reached ✓',
          color: fin.positive,
          backgroundColor: fin.positiveContainer,
        );
      case SavingsPaceStatus.ahead:
        return StatusPill(
          label:
              '+${AppFormatters.formatAmount(item.aheadBy, currencyCode: currencyCode, decimals: 0)} ahead',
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
              '${AppFormatters.formatAmount(item.remainingPlanThisPeriod, currencyCode: currencyCode, decimals: 0)} left',
          color: theme.colorScheme.onSurfaceVariant,
          backgroundColor: theme.colorScheme.surfaceContainerHigh,
        );
      case SavingsPaceStatus.noPlan:
        return StatusPill(
          label: 'No plan',
          color: theme.colorScheme.onSurfaceVariant,
          backgroundColor: theme.colorScheme.surfaceContainerHigh,
        );
    }
  }
}
