import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'compact_cards.dart';

enum OverviewAlertSeverity { warning, error }

class OverviewAlert {
  final String message;
  final OverviewAlertSeverity severity;

  const OverviewAlert({
    required this.message,
    this.severity = OverviewAlertSeverity.warning,
  });
}

/// Shared overview dashboard card (preserved API for tests and summary views).
class OverviewHeroCard extends StatelessWidget {
  final String title;
  final double income;
  final double planned;
  final double unallocated;
  final double spent;
  final double remaining;
  final double progress;
  final bool isOverBudget;
  final bool isBalanced;
  final bool isUnderAllocated;
  final List<OverviewAlert> alerts;
  final String currencyCode;

  const OverviewHeroCard({
    super.key,
    this.title = 'Monthly Overview',
    required this.income,
    required this.planned,
    required this.unallocated,
    required this.spent,
    required this.remaining,
    required this.progress,
    required this.isOverBudget,
    required this.isBalanced,
    required this.isUnderAllocated,
    this.alerts = const [],
    this.currencyCode = AppFormatters.defaultCurrencyCode,
  });

  double _cleanZero(double value) => value.abs() < 0.005 ? 0.0 : value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final pct = (progress.clamp(0.0, 1.0) * 100).round();

    final statusLabel = isOverBudget
        ? 'Over Budget'
        : isBalanced
        ? 'Balanced'
        : 'On Track';
    final statusColor = isOverBudget
        ? const Color(0xFFFCA5A5)
        : const Color(0xFF99F6E4);
    final statusBg = isOverBudget
        ? const Color(0x45EF4444)
        : Colors.white.withValues(alpha: 0.16);

    final unallocatedAccent = isBalanced
        ? const Color(0xFF6EE7B7)
        : isUnderAllocated
        ? const Color(0xFFFCD34D)
        : const Color(0xFFFCA5A5);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: [fin.heroStart, fin.heroEnd],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: fin.onHeroMuted,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  AppFormatters.formatAmount(
                                    _cleanZero(income),
                                    currencyCode: currencyCode,
                                  ),
                                  style: tabularAmountStyle(
                                    theme.textTheme.headlineSmall?.copyWith(
                                      color: fin.onHero,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'income',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: fin.onHeroMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOverBudget
                              ? Icons.warning_amber_rounded
                              : Icons.check_circle_outline_rounded,
                          size: 13,
                          color: statusColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          statusLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _HeroMetricTile(
                      label: 'Planned',
                      formattedAmount: AppFormatters.formatAmount(
                        _cleanZero(planned),
                        currencyCode: currencyCode,
                      ),
                      dotColor: const Color(0xFF5EEAD4),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HeroMetricTile(
                      label: 'Unallocated',
                      formattedAmount: AppFormatters.formatAmount(
                        _cleanZero(unallocated),
                        currencyCode: currencyCode,
                      ),
                      dotColor: unallocatedAccent,
                      valueColor: unallocatedAccent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _HeroMetricTile(
                      label: 'Spent',
                      formattedAmount: AppFormatters.formatAmount(
                        _cleanZero(spent),
                        currencyCode: currencyCode,
                      ),
                      dotColor: const Color(0xFFFCA5A5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HeroMetricTile(
                      label: 'Remaining',
                      formattedAmount: AppFormatters.formatAmount(
                        _cleanZero(remaining),
                        currencyCode: currencyCode,
                      ),
                      dotColor: const Color(0xFF6EE7B7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Spending progress',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: fin.onHeroMuted,
                    ),
                  ),
                  Text(
                    '$pct% used',
                    style: tabularAmountStyle(
                      theme.textTheme.labelSmall?.copyWith(
                        color: isOverBudget
                            ? const Color(0xFFFCA5A5)
                            : fin.onHero,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              AppProgressBar(
                value: progress,
                height: 5,
                color: isOverBudget ? const Color(0xFFF87171) : Colors.white,
                trackColor: Colors.white.withValues(alpha: 0.22),
              ),
            ],
          ),
        ),
        if (alerts.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...alerts.map((alert) {
            final isError = alert.severity == OverviewAlertSeverity.error;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: CompactStateBanner(
                message: alert.message,
                icon: isError
                    ? Icons.error_outline_rounded
                    : Icons.info_outline_rounded,
                color: isError ? fin.negative : fin.warning,
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _HeroMetricTile extends StatelessWidget {
  final String label;
  final String formattedAmount;
  final Color dotColor;
  final Color? valueColor;

  const _HeroMetricTile({
    required this.label,
    required this.formattedAmount,
    required this.dotColor,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fin.onHeroMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formattedAmount,
              style: tabularAmountStyle(
                theme.textTheme.titleMedium?.copyWith(
                  color: valueColor ?? fin.onHero,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
