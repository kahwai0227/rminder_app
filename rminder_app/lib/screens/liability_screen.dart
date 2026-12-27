import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../main.dart' show buildGlobalAppBarActions;
import '../models/models.dart' as models;
import '../providers/app_state.dart';
import '../services/period_summary_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/ui_intents.dart';
import '../widgets/compact_cards.dart';
import '../widgets/sheets/liability_sheets.dart';

class LiabilitiesPage extends StatefulWidget {
  const LiabilitiesPage({super.key});

  @override
  State<LiabilitiesPage> createState() => _LiabilitiesPageState();
}

class _LiabilitiesPageState extends State<LiabilitiesPage> {
  final ScrollController _liabScroll = ScrollController();
  bool _sheetOpenGuard = false;
  bool _archiveExpanded = false;

  @override
  void initState() {
    super.initState();
    UiIntents.editLiabilityId.addListener(_maybeOpenEditFromIntent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && UiIntents.editLiabilityId.value != null) {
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
    if (id == null || !mounted || _sheetOpenGuard) return;

    final allLiabilities = Provider.of<AppState>(
      context,
      listen: false,
    ).liabilities;
    models.Liability? target;
    for (final l in allLiabilities) {
      if (l.id == id) {
        target = l;
        break;
      }
    }
    if (target == null) return;

    UiIntents.editLiabilityId.value = null;
    _sheetOpenGuard = true;
    final liabilityToEdit = target;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        await showLiabilityFormSheet(context, existing: liabilityToEdit);
      } finally {
        if (mounted) _sheetOpenGuard = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final slice = context
        .select<
          AppState,
          ({
            List<models.Liability> activeLiabilities,
            List<models.Liability> archivedLiabilities,
            PeriodSummary summary,
            String currencyCode,
          })
        >(
          (s) => (
            activeLiabilities: s.activeLiabilities,
            archivedLiabilities: s.archivedLiabilities,
            summary: s.activePeriodSummary,
            currencyCode: s.currencyCode,
          ),
        );

    final activeLiabs = slice.activeLiabilities;
    final archivedLiabs = slice.archivedLiabilities;
    final summary = slice.summary;
    final activeDebts = summary.debts;
    final snowball = summary.snowball;
    final currencyCode = slice.currencyCode;
    final theme = Theme.of(context);
    final fin = context.financeColors;

    final liabById = <int, models.Liability>{
      for (final l in activeLiabs)
        if (l.id != null) l.id!: l,
    };

    final totalDebt = activeDebts.fold<double>(0.0, (s, d) => s + d.balance);
    final totalMin = activeDebts.fold<double>(0.0, (s, d) => s + d.plannedMin);
    final totalPaid = summary.totalDebtPaid;
    final minProgress = totalMin <= 0.005
        ? (totalPaid > 0.005 ? 1.0 : 0.0)
        : (totalPaid / totalMin).clamp(0.0, 1.0);

    final snowballValue = snowball.totalMonthsWithSnowball != null
        ? AppFormatters.formatMonthsEta(snowball.totalMonthsWithSnowball!)
        : '—';

    final String? kpiSubtext;
    if (snowball.monthsSaved > 0) {
      kpiSubtext = 'Saves ${snowball.monthsSaved} mo · excl. interest';
    } else if (snowball.totalMonthsWithSnowball != null) {
      kpiSubtext = 'Excl. interest (principal-only)';
    } else {
      kpiSubtext = null;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Liabilities'),
        actions: buildGlobalAppBarActions(context),
      ),
      body: Scrollbar(
        controller: _liabScroll,
        child: ListView(
          controller: _liabScroll,
          padding: kCompactPagePadding,
          children: [
            if (activeDebts.isNotEmpty) ...[
              CompactKpiStrip(
                headlineLabel: 'Total Debt',
                headlineValue: AppFormatters.formatAmount(
                  totalDebt,
                  currencyCode: currencyCode,
                ),
                headlineAction: summary.allDebtMinimumsMet
                    ? StatusPill(
                        label: 'All mins met ✓',
                        color: fin.positive,
                        backgroundColor: fin.positiveContainer,
                      )
                    : (snowball.monthsSaved > 0
                          ? StatusPill(
                              label: 'Saves ${snowball.monthsSaved} mo',
                              color: fin.positive,
                              backgroundColor: fin.positiveContainer,
                            )
                          : null),
                headlineSubtext: kpiSubtext,
                metrics: [
                  CompactKpiMetric(
                    label: 'Paid',
                    value: AppFormatters.formatAmount(
                      totalPaid,
                      currencyCode: currencyCode,
                      decimals: 0,
                    ),
                  ),
                  CompactKpiMetric(
                    label: 'Mins',
                    value:
                        '${summary.minimumsMetCount}/${summary.activeDebtCount}',
                    valueColor: summary.allDebtMinimumsMet
                        ? fin.positive
                        : null,
                  ),
                  CompactKpiMetric(
                    label: 'Snowball',
                    value: snowballValue,
                    valueColor: snowball.monthsSaved > 0 ? fin.positive : null,
                  ),
                ],
                progress: minProgress,
                progressColor: summary.allDebtMinimumsMet
                    ? fin.positive
                    : fin.debt,
                expandedContent: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _kpiDetailRow(
                      context,
                      label: 'Paid this period',
                      value: AppFormatters.formatAmount(
                        totalPaid,
                        currencyCode: currencyCode,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _kpiDetailRow(
                      context,
                      label: 'Monthly minimums',
                      value: AppFormatters.formatAmount(
                        totalMin,
                        currencyCode: currencyCode,
                      ),
                    ),
                    if (snowball.totalMonthsMinOnly != null) ...[
                      const SizedBox(height: 4),
                      _kpiDetailRow(
                        context,
                        label: 'Minimums-only payoff',
                        value: AppFormatters.formatMonthsEta(
                          snowball.totalMonthsMinOnly!,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: kCompactSectionGap),
            ],
            CompactSectionHeader(
              title: 'Liability Accounts',
              subtitle:
                  '${activeDebts.length} active ${activeDebts.length == 1 ? 'account' : 'accounts'}',
              trailing: TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
                onPressed: () => showLiabilityFormSheet(context),
              ),
            ),
            if (activeDebts.isEmpty)
              CompactEmptyState(
                icon: Icons.celebration_outlined,
                accentColor: fin.positive,
                title: 'Debt-free! 🎉',
                message:
                    'No active liabilities. Add a loan or credit card anytime to track payoff.',
                action: FilledButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add liability'),
                  onPressed: () => showLiabilityFormSheet(context),
                ),
              )
            else
              GroupedSurface(
                children: [
                  for (final debt in activeDebts)
                    _buildLiabilityRow(
                      context,
                      theme: theme,
                      fin: fin,
                      debt: debt,
                      liability: liabById[debt.liabilityId],
                      currencyCode: currencyCode,
                    ),
                ],
              ),
            if (archivedLiabs.isNotEmpty) ...[
              const SizedBox(height: kCompactSectionGap),
              _buildArchivedSection(
                context,
                theme: theme,
                fin: fin,
                archived: archivedLiabs,
                currencyCode: currencyCode,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _kpiDetailRow(
    BuildContext context, {
    required String label,
    required String value,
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
            theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildLiabilityRow(
    BuildContext context, {
    required ThemeData theme,
    required FinanceColors fin,
    required DebtItemSummary debt,
    required models.Liability? liability,
    required String currencyCode,
  }) {
    final hasMin = debt.plannedMin > 0.005;
    final minMet = hasMin && debt.remainingMin <= 0.005;

    final String subtitle;
    if (hasMin) {
      final minStr = AppFormatters.formatAmount(
        debt.plannedMin,
        currencyCode: currencyCode,
        decimals: 0,
      );
      if (debt.estimatedMonthsToPayoff != null &&
          debt.estimatedMonthsToPayoff! > 0) {
        subtitle =
            'Min $minStr · ${AppFormatters.formatMonthsEta(debt.estimatedMonthsToPayoff!)}';
      } else if (debt.balance <= 0.005) {
        subtitle = 'Min $minStr · Paid off';
      } else {
        subtitle = 'Min $minStr/mo';
      }
    } else if (debt.paidThisPeriod > 0.005) {
      subtitle =
          'Paid ${AppFormatters.formatAmount(debt.paidThisPeriod, currencyCode: currencyCode, decimals: 0)} this period';
    } else {
      subtitle = 'No monthly minimum set';
    }

    final Widget statusPill;
    if (!hasMin) {
      statusPill = debt.paidThisPeriod > 0.005
          ? StatusPill(
              label: 'Paid',
              color: fin.positive,
              backgroundColor: fin.positiveContainer,
            )
          : StatusPill(
              label: 'No min',
              color: theme.colorScheme.onSurfaceVariant,
              backgroundColor: theme.colorScheme.surfaceContainerHigh,
            );
    } else if (minMet) {
      statusPill = StatusPill(
        label: 'Min met ✓',
        color: fin.positive,
        backgroundColor: fin.positiveContainer,
      );
    } else {
      statusPill = StatusPill(
        label:
            '${AppFormatters.formatAmount(debt.remainingMin, currencyCode: currencyCode, decimals: 0)} due',
        color: fin.warning,
        backgroundColor: fin.warningContainer,
      );
    }

    return CompactListRow(
      icon: Icons.credit_card_outlined,
      iconColor: minMet ? fin.positive : fin.debt,
      iconBackgroundColor: minMet ? fin.positiveContainer : fin.debtContainer,
      title: debt.name,
      titleBadge: debt.isSnowballFocus
          ? StatusPill(
              label: 'Focus',
              color: fin.debt,
              backgroundColor: fin.debtContainer,
              icon: Icons.bolt_rounded,
            )
          : null,
      subtitle: subtitle,
      trailingPrimary: AppFormatters.formatAmount(
        debt.balance,
        currencyCode: currencyCode,
      ),
      trailingBadge: statusPill,
      progress: debt.minProgress,
      progressColor: minMet ? fin.positive : fin.debt,
      onTap: liability == null
          ? null
          : () => showLiabilityActionSheet(
              context,
              liability: liability,
              summary: debt,
            ),
    );
  }

  Widget _buildArchivedSection(
    BuildContext context, {
    required ThemeData theme,
    required FinanceColors fin,
    required List<models.Liability> archived,
    required String currencyCode,
  }) {
    return GroupedSurface(
      dividerIndent: 12,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _archiveExpanded = !_archiveExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_outlined,
                    size: 18,
                    color: fin.positive,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Paid-off archive (${archived.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _archiveExpanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_archiveExpanded)
          for (final liab in archived)
            CompactListRow(
              icon: Icons.check_circle_outline,
              iconColor: fin.positive,
              iconBackgroundColor: fin.positiveContainer,
              title: liab.name,
              subtitle: 'Archived · Balance cleared',
              trailingPrimary: AppFormatters.formatAmount(
                liab.balance,
                currencyCode: currencyCode,
              ),
              trailingBadge: StatusPill(
                label: 'Paid off ✓',
                color: fin.positive,
                backgroundColor: fin.positiveContainer,
              ),
              onTap: () => confirmAndDeleteLiability(context, liab),
            ),
      ],
    );
  }
}
