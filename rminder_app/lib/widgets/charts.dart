import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class CategoryBreakdown {
  final String name;
  final double spent;
  final double limit;
  final int? categoryId;
  const CategoryBreakdown({
    required this.name,
    required this.spent,
    required this.limit,
    this.categoryId,
  });
}

class MonthlySummary {
  final double totalSpent;
  final double totalLimit;
  final double totalRemaining;
  final List<CategoryBreakdown> breakdown;
  const MonthlySummary({
    required this.totalSpent,
    required this.totalLimit,
    required this.totalRemaining,
    required this.breakdown,
  });
}

class BudgetAllocationChart extends StatefulWidget {
  final List<CategoryBreakdown> breakdown;
  final ValueChanged<CategoryBreakdown>? onSliceTap;
  final double unallocatedAmount;
  final bool compactLegend;

  const BudgetAllocationChart({
    super.key,
    required this.breakdown,
    this.onSliceTap,
    this.unallocatedAmount = 0,
    this.compactLegend = true,
  });

  @override
  State<BudgetAllocationChart> createState() => _BudgetAllocationChartState();
}

class _BudgetAllocationChartState extends State<BudgetAllocationChart> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final breakdown = widget.breakdown;
    final categoriesTotal = breakdown.fold<double>(0, (s, c) => s + c.limit);
    final double extraUnallocated = widget.unallocatedAmount > 0
        ? widget.unallocatedAmount
        : 0.0;
    final total = categoriesTotal + extraUnallocated;
    if (total <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            'No budget allocated yet',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    const double labelThreshold = 8.0;
    final unallocatedColor = theme.brightness == Brightness.dark
        ? const Color(0xFF475569)
        : const Color(0xFF94A3B8);

    final legendEntries = <_LegendEntry>[];
    for (final entry in breakdown.asMap().entries) {
      final idx = entry.key;
      final cat = entry.value;
      final color = kChartPalette[idx % kChartPalette.length];
      final percent = (cat.limit / total) * 100;
      legendEntries.add(
        _LegendEntry(
          label: cat.name,
          color: color,
          percent: percent,
          amount: cat.limit,
        ),
      );
    }
    if (extraUnallocated > 0) {
      final percent = (extraUnallocated / total) * 100;
      legendEntries.add(
        _LegendEntry(
          label: 'Unallocated',
          color: unallocatedColor,
          percent: percent,
          amount: extraUnallocated,
        ),
      );
    }

    // Center readout reflects touched slice or total budget
    String centerTitle = 'Total';
    String centerValue = '₹${total.toStringAsFixed(0)}';
    if (_touchedIndex >= 0 && _touchedIndex < legendEntries.length) {
      final selected = legendEntries[_touchedIndex];
      centerTitle = selected.label.length > 12
          ? '${selected.label.substring(0, 12)}…'
          : selected.label;
      centerValue = '${selected.percent.toStringAsFixed(0)}%';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 220,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  pieTouchData: PieTouchData(
                    touchCallback: (event, pieTouchResponse) {
                      if (!event.isInterestedForInteractions ||
                          pieTouchResponse == null ||
                          pieTouchResponse.touchedSection == null) {
                        if (_touchedIndex != -1) {
                          setState(() => _touchedIndex = -1);
                        }
                        return;
                      }
                      final idx =
                          pieTouchResponse.touchedSection!.touchedSectionIndex;
                      if (idx != _touchedIndex) {
                        setState(() => _touchedIndex = idx);
                      }
                      if (event is FlTapUpEvent && idx >= 0) {
                        if (idx < breakdown.length) {
                          widget.onSliceTap?.call(breakdown[idx]);
                        } else if (extraUnallocated > 0 &&
                            idx == breakdown.length) {
                          widget.onSliceTap?.call(
                            CategoryBreakdown(
                              name: 'Unallocated',
                              spent: 0,
                              limit: extraUnallocated,
                            ),
                          );
                        }
                      }
                    },
                  ),
                  sectionsSpace: 3,
                  centerSpaceRadius: 52,
                  sections: [
                    ...breakdown.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final cat = entry.value;
                      final isTouched = idx == _touchedIndex;
                      final percent = (cat.limit / total) * 100;
                      return PieChartSectionData(
                        value: cat.limit,
                        title: percent >= labelThreshold
                            ? '${percent.toStringAsFixed(0)}%'
                            : '',
                        color: kChartPalette[idx % kChartPalette.length],
                        radius: isTouched ? 58 : 50,
                        titleStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      );
                    }),
                    if (extraUnallocated > 0)
                      PieChartSectionData(
                        value: extraUnallocated,
                        title:
                            ((extraUnallocated / total) * 100) >= labelThreshold
                            ? '${((extraUnallocated / total) * 100).toStringAsFixed(0)}%'
                            : '',
                        color: unallocatedColor,
                        radius: _touchedIndex == breakdown.length ? 58 : 50,
                        titleStyle: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
              IgnorePointer(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      centerTitle,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      centerValue,
                      style: tabularAmountStyle(
                        theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _ChartLegend(entries: legendEntries, compact: widget.compactLegend),
      ],
    );
  }
}

class _LegendEntry {
  final String label;
  final Color color;
  final double percent;
  final double amount;
  const _LegendEntry({
    required this.label,
    required this.color,
    required this.percent,
    required this.amount,
  });
}

class _ChartLegend extends StatefulWidget {
  final List<_LegendEntry> entries;
  final bool compact;
  const _ChartLegend({required this.entries, this.compact = true});

  @override
  State<_ChartLegend> createState() => _ChartLegendState();
}

class _ChartLegendState extends State<_ChartLegend> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = widget.entries;
    if (entries.isEmpty) return const SizedBox.shrink();

    const maxVisible = 6;
    final showToggle = widget.compact && entries.length > maxVisible;
    final visibleEntries = (widget.compact && !_expanded)
        ? entries.take(maxVisible).toList()
        : entries;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: visibleEntries.map((e) {
            final label = e.label.length > 14
                ? '${e.label.substring(0, 14)}…'
                : e.label;
            final pctStr = e.percent < 0.5
                ? '<1%'
                : '${e.percent.toStringAsFixed(0)}%';
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.65,
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: e.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    pctStr,
                    style: tabularAmountStyle(
                      theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        if (showToggle)
          Padding(
            padding: const EdgeInsets.only(top: 6.0),
            child: TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 0),
              ),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(
                _expanded
                    ? 'Show less'
                    : 'Show all (${entries.length - maxVisible} more)',
              ),
            ),
          ),
      ],
    );
  }
}

class ThermometerBar extends StatelessWidget {
  final double value;
  final double max;
  final Color? color;
  final double height;
  final BorderRadiusGeometry borderRadius;

  const ThermometerBar({
    super.key,
    required this.value,
    required this.max,
    this.color,
    this.height = 10,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final ratio = max <= 0 ? 0.0 : value / max;
    final clamped = ratio.clamp(0.0, 1.0);
    final over = value > max;
    final warning = !over && ratio >= 0.85;

    final fillColor = over
        ? fin.negative
        : warning
        ? fin.warning
        : (color ?? theme.colorScheme.primary);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final fillWidth = width * clamped;
        return Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: borderRadius,
          ),
          alignment: Alignment.centerLeft,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            height: height,
            width: fillWidth,
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: borderRadius,
            ),
          ),
        );
      },
    );
  }
}
