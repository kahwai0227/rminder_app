import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../services/period_summary_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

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
  final bool compactHorizontal;
  final String currencyCode;

  const BudgetAllocationChart({
    super.key,
    required this.breakdown,
    this.onSliceTap,
    this.unallocatedAmount = 0,
    this.compactLegend = true,
    this.compactHorizontal = false,
    this.currencyCode = AppFormatters.defaultCurrencyCode,
  });

  @override
  State<BudgetAllocationChart> createState() => _BudgetAllocationChartState();
}

class _BudgetAllocationChartState extends State<BudgetAllocationChart> {
  int _touchedIndex = -1;
  bool _legendExpanded = false;

  void _handleSelectIndex(
    int idx,
    List<CategoryBreakdown> breakdown,
    double extraUnallocated,
  ) {
    if (idx < 0) return;
    if (idx < breakdown.length) {
      widget.onSliceTap?.call(breakdown[idx]);
    } else if (extraUnallocated > 0 && idx == breakdown.length) {
      widget.onSliceTap?.call(
        CategoryBreakdown(
          name: 'Unallocated',
          spent: 0,
          limit: extraUnallocated,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final breakdown = widget.breakdown
        .where((c) => c.limit.isFinite && c.limit > 0)
        .toList();
    final categoriesTotal = breakdown.fold<double>(0, (s, c) => s + c.limit);
    final double extraUnallocated =
        (widget.unallocatedAmount.isFinite && widget.unallocatedAmount > 0)
        ? widget.unallocatedAmount
        : 0.0;
    final total = categoriesTotal + extraUnallocated;
    if (total <= 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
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
          index: idx,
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
          index: breakdown.length,
          label: 'Unallocated',
          color: unallocatedColor,
          percent: percent,
          amount: extraUnallocated,
        ),
      );
    }

    String centerTitle = 'Total';
    String centerValue = AppFormatters.formatCompact(
      total,
      currencyCode: widget.currencyCode,
    );
    if (_touchedIndex >= 0 && _touchedIndex < legendEntries.length) {
      final selected = legendEntries[_touchedIndex];
      centerTitle = selected.label.length > 10
          ? '${selected.label.substring(0, 10)}…'
          : selected.label;
      centerValue = '${selected.percent.toStringAsFixed(0)}%';
    }

    if (widget.compactHorizontal) {
      return _buildCompactHorizontal(
        theme: theme,
        breakdown: breakdown,
        extraUnallocated: extraUnallocated,
        total: total,
        unallocatedColor: unallocatedColor,
        legendEntries: legendEntries,
        centerTitle: centerTitle,
        centerValue: centerValue,
      );
    }

    return _buildStacked(
      theme: theme,
      breakdown: breakdown,
      extraUnallocated: extraUnallocated,
      total: total,
      unallocatedColor: unallocatedColor,
      legendEntries: legendEntries,
      centerTitle: centerTitle,
      centerValue: centerValue,
    );
  }

  Widget _buildDonut({
    required ThemeData theme,
    required List<CategoryBreakdown> breakdown,
    required double extraUnallocated,
    required double total,
    required Color unallocatedColor,
    required String centerTitle,
    required String centerValue,
    required double size,
    required double centerSpaceRadius,
    required double baseRadius,
    required double touchedRadius,
    required bool showSliceTitles,
  }) {
    const double labelThreshold = 8.0;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: PieChart(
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
                      _handleSelectIndex(idx, breakdown, extraUnallocated);
                    }
                  },
                ),
                sectionsSpace: 2,
                centerSpaceRadius: centerSpaceRadius,
                sections: [
                  ...breakdown.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final cat = entry.value;
                    final isTouched = idx == _touchedIndex;
                    final percent = (cat.limit / total) * 100;
                    return PieChartSectionData(
                      value: cat.limit,
                      title: showSliceTitles && percent >= labelThreshold
                          ? '${percent.toStringAsFixed(0)}%'
                          : '',
                      color: kChartPalette[idx % kChartPalette.length],
                      radius: isTouched ? touchedRadius : baseRadius,
                      titleStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    );
                  }),
                  if (extraUnallocated > 0)
                    PieChartSectionData(
                      value: extraUnallocated,
                      title:
                          showSliceTitles &&
                              ((extraUnallocated / total) * 100) >=
                                  labelThreshold
                          ? '${((extraUnallocated / total) * 100).toStringAsFixed(0)}%'
                          : '',
                      color: unallocatedColor,
                      radius: _touchedIndex == breakdown.length
                          ? touchedRadius
                          : baseRadius,
                      titleStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
            ),
          ),
          IgnorePointer(
            child: SizedBox(
              width: centerSpaceRadius * 1.8,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    centerTitle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      centerValue,
                      style: tabularAmountStyle(
                        theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      maxLines: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactHorizontal({
    required ThemeData theme,
    required List<CategoryBreakdown> breakdown,
    required double extraUnallocated,
    required double total,
    required Color unallocatedColor,
    required List<_LegendEntry> legendEntries,
    required String centerTitle,
    required String centerValue,
  }) {
    const maxVisible = 5;
    final showToggle = widget.compactLegend && legendEntries.length > maxVisible;
    final visible = (widget.compactLegend && !_legendExpanded)
        ? legendEntries.take(maxVisible).toList()
        : legendEntries;

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        if (constraints.maxWidth < 290 || textScale > 1.15) {
          return _buildStacked(
            theme: theme,
            breakdown: breakdown,
            extraUnallocated: extraUnallocated,
            total: total,
            unallocatedColor: unallocatedColor,
            legendEntries: legendEntries,
            centerTitle: centerTitle,
            centerValue: centerValue,
          );
        }

        final tight = constraints.maxWidth < 330;
        final donutSize = tight ? 112.0 : 132.0;
        final centerSpace = tight ? 30.0 : 36.0;
        final baseRadius = tight ? 20.0 : 24.0;
        final touchedRadius = tight ? 24.0 : 28.0;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildDonut(
                  theme: theme,
                  breakdown: breakdown,
                  extraUnallocated: extraUnallocated,
                  total: total,
                  unallocatedColor: unallocatedColor,
                  centerTitle: centerTitle,
                  centerValue: centerValue,
                  size: donutSize,
                  centerSpaceRadius: centerSpace,
                  baseRadius: baseRadius,
                  touchedRadius: touchedRadius,
                  showSliceTitles: false,
                ),
                SizedBox(width: tight ? 8 : 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final e in visible)
                        Semantics(
                          button: widget.onSliceTap != null,
                          label:
                              '${e.label}, ${e.percent < 0.5 ? '<1%' : '${e.percent.toStringAsFixed(0)}%'}, ${AppFormatters.formatCompact(e.amount, currencyCode: widget.currencyCode)}',
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: widget.onSliceTap != null
                                  ? () => _handleSelectIndex(
                                      e.index,
                                      breakdown,
                                      extraUnallocated,
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(6),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: widget.onSliceTap != null
                                      ? 32
                                      : 24,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                    horizontal: 2,
                                  ),
                                  child: Row(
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
                                      Expanded(
                                        child: Text(
                                          e.label,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        e.percent < 0.5
                                            ? '<1%'
                                            : '${e.percent.toStringAsFixed(0)}%',
                                        style: tabularAmountStyle(
                                          theme.textTheme.labelSmall?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        AppFormatters.formatCompact(
                                          e.amount,
                                          currencyCode: widget.currencyCode,
                                        ),
                                        style: tabularAmountStyle(
                                          theme.textTheme.labelSmall?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (showToggle)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: const Size(44, 36),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  onPressed: () =>
                      setState(() => _legendExpanded = !_legendExpanded),
                  child: Text(
                    _legendExpanded
                        ? 'Show less'
                        : 'Show all (+${legendEntries.length - maxVisible})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildStacked({
    required ThemeData theme,
    required List<CategoryBreakdown> breakdown,
    required double extraUnallocated,
    required double total,
    required Color unallocatedColor,
    required List<_LegendEntry> legendEntries,
    required String centerTitle,
    required String centerValue,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: _buildDonut(
            theme: theme,
            breakdown: breakdown,
            extraUnallocated: extraUnallocated,
            total: total,
            unallocatedColor: unallocatedColor,
            centerTitle: centerTitle,
            centerValue: centerValue,
            size: 200,
            centerSpaceRadius: 48,
            baseRadius: 44,
            touchedRadius: 50,
            showSliceTitles: true,
          ),
        ),
        const SizedBox(height: 10),
        _ChartLegend(entries: legendEntries, compact: widget.compactLegend),
      ],
    );
  }
}

class _LegendEntry {
  final int index;
  final String label;
  final Color color;
  final double percent;
  final double amount;
  const _LegendEntry({
    required this.index,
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
          spacing: 6,
          runSpacing: 6,
          children: visibleEntries.map((e) {
            final label = e.label.length > 14
                ? '${e.label.substring(0, 14)}…'
                : e.label;
            final pctStr = e.percent < 0.5
                ? '<1%'
                : '${e.percent.toStringAsFixed(0)}%';
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: e.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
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
            padding: const EdgeInsets.only(top: 4),
            child: TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                minimumSize: const Size(0, 28),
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

/// Multi-period Spending / Debt / Savings comparison line chart wrapped in [RepaintBoundary].
class PeriodComparisonLineChart extends StatelessWidget {
  final List<PeriodTrendPoint> points;
  final String currencyCode;
  final double height;
  final bool showLegendHeader;

  const PeriodComparisonLineChart({
    super.key,
    required this.points,
    this.currencyCode = AppFormatters.defaultCurrencyCode,
    this.height = 200,
    this.showLegendHeader = true,
  });

  double _safeMetric(double v) => (v.isFinite && v >= 0) ? v : 0.0;

  LineChartBarData _buildSeries({
    required double Function(PeriodTrendPoint p) valueOf,
    required Color color,
    List<int>? dashArray,
    required FlDotPainter Function(FlSpot, double, LineChartBarData, int)
    dotPainter,
  }) {
    return LineChartBarData(
      spots: [
        for (var i = 0; i < points.length; i++)
          FlSpot(i.toDouble(), _safeMetric(valueOf(points[i]))),
      ],
      isCurved: points.length > 2,
      preventCurveOverShooting: true,
      color: color,
      barWidth: 2.4,
      dashArray: dashArray,
      isStrokeCapRound: true,
      dotData: FlDotData(show: true, getDotPainter: dotPainter),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.14), color.withValues(alpha: 0.0)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
    );
  }

  String _shortLabel(DateTime d) => '${d.day}/${d.month}';

  String _metricLine(String label, double value) {
    final left = label.padRight(9);
    final amount = AppFormatters.formatAmount(
      value,
      currencyCode: currencyCode,
    ).padLeft(13);
    return '$left: $amount';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    if (points.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text(
            'No period trend data yet.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final maxY = points
        .expand(
          (p) => [
            _safeMetric(p.spending),
            _safeMetric(p.debtPaid),
            _safeMetric(p.savingsContributed),
          ],
        )
        .fold<double>(0, (m, v) => v > m ? v : m);
    final chartMaxY = maxY <= 0 ? 1.0 : (maxY * 1.2);
    final showEvery = points.length <= 5
        ? 1
        : points.length <= 8
        ? 2
        : 3;

    final spendingColor = fin.negative;
    final debtColor = fin.debt;
    final savingsColor = fin.savings;
    final maxX = points.length <= 1 ? 1.0 : (points.length - 1).toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showLegendHeader) ...[
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _inlineLegendSwatch(
                theme,
                spendingColor,
                'Spending',
                pattern: _LegendPattern.solid,
              ),
              _inlineLegendSwatch(
                theme,
                debtColor,
                'Debt',
                pattern: _LegendPattern.dashed,
              ),
              _inlineLegendSwatch(
                theme,
                savingsColor,
                'Savings',
                pattern: _LegendPattern.dotted,
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: height,
          child: RepaintBoundary(
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: maxX,
                minY: 0,
                maxY: chartMaxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: chartMaxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.55,
                    ),
                    strokeWidth: 0.75,
                    dashArray: const [4, 4],
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border(
                    left: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    bottom: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 52,
                      getTitlesWidget: (value, meta) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          AppFormatters.formatCompact(
                            value,
                            currencyCode: currencyCode,
                          ),
                          style: tabularAmountStyle(
                            theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      reservedSize: 24,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= points.length) {
                          return const SizedBox.shrink();
                        }
                        final shouldShow =
                            idx == 0 ||
                            idx == points.length - 1 ||
                            idx % showEvery == 0;
                        if (!shouldShow) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            _shortLabel(points[idx].periodStart),
                            style: tabularAmountStyle(
                              theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    maxContentWidth: 280,
                    tooltipBorderRadius: BorderRadius.circular(10),
                    tooltipPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    tooltipMargin: 10,
                    getTooltipColor: (_) => const Color(0xFF111827),
                    getTooltipItems: (spots) {
                      final valueStyle =
                          theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                            height: 1.35,
                          ) ??
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'monospace',
                            height: 1.35,
                          );

                      final valuesByIndex = <int, double>{
                        for (final spot in spots) spot.barIndex: spot.y,
                      };

                      return spots.asMap().entries.map((entry) {
                        final rowIndex = entry.key;
                        final spot = entry.value;
                        final idx = spot.x.toInt().clamp(0, points.length - 1);
                        if (rowIndex > 0) return null;

                        final dateHeader =
                            '${_shortLabel(points[idx].periodStart)}\n';
                        final spending = _metricLine(
                          'Spending',
                          valuesByIndex[0] ?? 0,
                        );
                        final debtPaid = _metricLine(
                          'Debt paid',
                          valuesByIndex[1] ?? 0,
                        );
                        final savings = _metricLine(
                          'Savings',
                          valuesByIndex[2] ?? 0,
                        );

                        return LineTooltipItem(
                          '$dateHeader$spending\n$debtPaid\n$savings',
                          valueStyle,
                          textAlign: TextAlign.left,
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  _buildSeries(
                    valueOf: (p) => p.spending,
                    color: spendingColor,
                    dotPainter: (spot, pct, bar, index) => FlDotCirclePainter(
                      radius: 3.2,
                      color: spendingColor,
                      strokeWidth: 1.5,
                      strokeColor: Colors.white,
                    ),
                  ),
                  _buildSeries(
                    valueOf: (p) => p.debtPaid,
                    color: debtColor,
                    dashArray: const [6, 4],
                    dotPainter: (spot, pct, bar, index) => FlDotSquarePainter(
                      size: 6,
                      color: debtColor,
                      strokeWidth: 1.4,
                      strokeColor: Colors.white,
                    ),
                  ),
                  _buildSeries(
                    valueOf: (p) => p.savingsContributed,
                    color: savingsColor,
                    dashArray: const [2, 3],
                    dotPainter: (spot, pct, bar, index) => FlDotCirclePainter(
                      radius: 3.4,
                      color: theme.colorScheme.surfaceContainerLow,
                      strokeWidth: 2,
                      strokeColor: savingsColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _inlineLegendSwatch(
    ThemeData theme,
    Color color,
    String label, {
    required _LegendPattern pattern,
  }) {
    final Widget swatch;
    switch (pattern) {
      case _LegendPattern.solid:
        swatch = Container(
          width: 14,
          height: 3,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      case _LegendPattern.dashed:
        swatch = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 6, height: 3, color: color),
            const SizedBox(width: 2),
            Container(width: 6, height: 3, color: color),
          ],
        );
      case _LegendPattern.dotted:
        swatch = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 3,
              height: 3,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 2),
            Container(
              width: 3,
              height: 3,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 2),
            Container(
              width: 3,
              height: 3,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          ],
        );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

enum _LegendPattern { solid, dashed, dotted }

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
    this.height = 6,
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
            duration: const Duration(milliseconds: 240),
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
