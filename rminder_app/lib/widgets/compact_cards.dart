import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

const EdgeInsets kCompactPagePadding = EdgeInsets.fromLTRB(12, 4, 12, 24);
const EdgeInsets kCompactPagePaddingWithFab = EdgeInsets.fromLTRB(
  12,
  4,
  12,
  84,
);
const double kCompactSectionGap = 10;
const double kCompactSurfaceRadius = 14;
const EdgeInsets kCompactRowPadding = EdgeInsets.symmetric(
  horizontal: 12,
  vertical: 9,
);

TextStyle compactSectionTitleStyle(BuildContext context) {
  final theme = Theme.of(context);
  return (theme.textTheme.labelMedium ?? const TextStyle(fontSize: 12)).copyWith(
    fontWeight: FontWeight.w700,
    letterSpacing: 0.4,
    color: theme.colorScheme.onSurfaceVariant,
  );
}

TextStyle compactMutedStyle(BuildContext context) {
  final theme = Theme.of(context);
  return (theme.textTheme.bodySmall ?? const TextStyle(fontSize: 12)).copyWith(
    color: theme.colorScheme.onSurfaceVariant,
  );
}

/// Shows a calm floating SnackBar (3s default) with an optional Undo action.
void showUndoSnackBar(
  BuildContext context, {
  required String message,
  VoidCallback? onUndo,
  String undoLabel = 'Undo',
  Duration duration = const Duration(seconds: 3),
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
      duration: duration,
      behavior: SnackBarBehavior.floating,
      showCloseIcon: onUndo == null,
      action: onUndo != null
          ? SnackBarAction(label: undoLabel, onPressed: onUndo)
          : null,
    ),
  );
}

// ============================================================================
// High-Density Flat Mobile Primitives
// ============================================================================

/// Flat 1dp-bordered container with 14dp radius and 0.75dp hairline dividers.
/// Replaces card-in-card nesting across all primary screens.
class GroupedSurface extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry margin;
  final double dividerIndent;
  final double dividerEndIndent;
  final bool showDividers;
  final Color? backgroundColor;
  final double radius;

  const GroupedSurface({
    super.key,
    required this.children,
    this.margin = EdgeInsets.zero,
    this.dividerIndent = 52,
    this.dividerEndIndent = 12,
    this.showDividers = true,
    this.backgroundColor,
    this.radius = kCompactSurfaceRadius,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = theme.colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.85 : 0.75,
    );

    final spaced = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      spaced.add(children[i]);
      if (showDividers && i < children.length - 1) {
        spaced.add(
          Divider(
            height: 0.75,
            thickness: 0.75,
            indent: dividerIndent,
            endIndent: dividerEndIndent,
            color: borderColor,
          ),
        );
      }
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: backgroundColor ?? theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: spaced,
        ),
      ),
    );
  }
}

/// Dense 52-60dp mobile row with 32dp icon badge, optional inline 4dp hairline
/// progress bar, right-aligned tabular figures, and zero trailing 3-dot clutter.
class CompactListRow extends StatelessWidget {
  final Widget? leading;
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final String title;
  final Widget? titleBadge;
  final String? subtitle;
  final Widget? subtitleWidget;
  final String? trailingPrimary;
  final Color? trailingPrimaryColor;
  final String? trailingSecondary;
  final Color? trailingSecondaryColor;
  final Widget? trailingBadge;
  final Widget? trailingWidget;
  final double? progress;
  final Color? progressColor;
  final bool isOverProgress;
  final bool isNearProgress;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;

  const CompactListRow({
    super.key,
    this.leading,
    this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    required this.title,
    this.titleBadge,
    this.subtitle,
    this.subtitleWidget,
    this.trailingPrimary,
    this.trailingPrimaryColor,
    this.trailingSecondary,
    this.trailingSecondaryColor,
    this.trailingBadge,
    this.trailingWidget,
    this.progress,
    this.progressColor,
    this.isOverProgress = false,
    this.isNearProgress = false,
    this.onTap,
    this.onLongPress,
    this.padding = kCompactRowPadding,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;

    final effectiveLeading =
        leading ??
        (icon != null
            ? CategoryIconBadge(
                icon: icon!,
                color: iconColor ?? theme.colorScheme.primary,
                backgroundColor: iconBackgroundColor,
                size: 32,
                iconSize: 16,
              )
            : null);

    final resolvedProgressColor = isOverProgress
        ? fin.negative
        : isNearProgress
        ? fin.warning
        : (progressColor ?? theme.colorScheme.primary);

    final hasLine2 =
        subtitle != null ||
        subtitleWidget != null ||
        trailingSecondary != null ||
        trailingBadge != null;

    final rowContent = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (effectiveLeading != null) ...[
              effectiveLeading,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxW = constraints.maxWidth.isFinite
                      ? constraints.maxWidth
                      : 280.0;
                  final maxTrailingW = (maxW * 0.45).clamp(0.0, 220.0);
                  final maxBadgeW = (maxW * 0.28).clamp(0.0, 140.0);

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    title,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (titleBadge != null) ...[
                                  const SizedBox(width: 6),
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: maxBadgeW,
                                    ),
                                    child: titleBadge!,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (trailingPrimary != null) ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: maxTrailingW,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  trailingPrimary!,
                                  style: tabularAmountStyle(
                                    theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color:
                                          trailingPrimaryColor ??
                                          theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (hasLine2) ...[
                        const SizedBox(height: 2),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child:
                                  subtitleWidget ??
                                  (subtitle != null
                                      ? Text(
                                          subtitle!,
                                          style: tabularAmountStyle(
                                            compactMutedStyle(context),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        )
                                      : const SizedBox.shrink()),
                            ),
                            if (trailingSecondary != null ||
                                trailingBadge != null) ...[
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxTrailingW,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (trailingSecondary != null)
                                      Flexible(
                                        child: Text(
                                          trailingSecondary!,
                                          style: tabularAmountStyle(
                                            theme.textTheme.bodySmall?.copyWith(
                                              color:
                                                  trailingSecondaryColor ??
                                                  theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                              fontWeight:
                                                  trailingSecondaryColor != null
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    if (trailingSecondary != null &&
                                        trailingBadge != null)
                                      const SizedBox(width: 5),
                                    if (trailingBadge != null)
                                      Flexible(
                                        flex: 0,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: trailingSecondary != null
                                                ? maxBadgeW
                                                : maxTrailingW,
                                          ),
                                          child: trailingBadge!,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                      if (progress != null) ...[
                        const SizedBox(height: 6),
                        AppProgressBar(
                          value: progress!,
                          height: 4,
                          color: resolvedProgressColor,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            if (trailingWidget != null) ...[
              const SizedBox(width: 6),
              trailingWidget!,
            ],
          ],
        ),
      ),
    );

    if (onTap == null && onLongPress == null) return rowContent;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: rowContent,
      ),
    );
  }
}

/// Single metric column inside [CompactKpiStrip].
class CompactKpiMetric {
  final String label;
  final String value;
  final Color? valueColor;

  const CompactKpiMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });
}

/// A weighted segment for stacked proportional bars in [CompactKpiStrip].
class StackedBarSegment {
  final double fraction;
  final Color color;

  const StackedBarSegment({required this.fraction, required this.color});
}

/// 88-104dp expandable top summary strip with optional action pill, 3-column
/// tabular KPI row, thin progress/stacked hairline, and expandable breakdown.
class CompactKpiStrip extends StatefulWidget {
  final String headlineLabel;
  final String? headlineValue;
  final Color? headlineValueColor;
  final String? headlineSubtext;
  final Widget? headlineAction;
  final List<CompactKpiMetric> metrics;
  final double? progress;
  final Color? progressColor;
  final List<StackedBarSegment>? stackedSegments;
  final Widget? expandedContent;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry margin;

  const CompactKpiStrip({
    super.key,
    required this.headlineLabel,
    this.headlineValue,
    this.headlineValueColor,
    this.headlineSubtext,
    this.headlineAction,
    required this.metrics,
    this.progress,
    this.progressColor,
    this.stackedSegments,
    this.expandedContent,
    this.initiallyExpanded = false,
    this.margin = EdgeInsets.zero,
  });

  @override
  State<CompactKpiStrip> createState() => _CompactKpiStripState();
}

class _CompactKpiStripState extends State<CompactKpiStrip> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = theme.colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.85 : 0.75,
    );
    final canExpand = widget.expandedContent != null;

    final body = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 320.0;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.headlineLabel,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (widget.headlineValue != null) ...[
                          const SizedBox(height: 1),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              widget.headlineValue!,
                              style: tabularAmountStyle(
                                theme.textTheme.headlineSmall?.copyWith(
                                  color:
                                      widget.headlineValueColor ??
                                      theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              maxLines: 1,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.headlineAction != null) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxW * 0.55),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: widget.headlineAction!,
                      ),
                    ),
                  ] else if (widget.headlineSubtext != null) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.headlineSubtext!,
                        style: tabularAmountStyle(compactMutedStyle(context)),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          if (widget.headlineAction != null &&
              widget.headlineSubtext != null) ...[
            const SizedBox(height: 2),
            Text(
              widget.headlineSubtext!,
              style: tabularAmountStyle(compactMutedStyle(context)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (widget.metrics.isNotEmpty) ...[
            const SizedBox(height: 8),
            Divider(height: 0.75, thickness: 0.75, color: borderColor),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.metrics.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.metrics[i].label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            widget.metrics[i].value,
                            style: tabularAmountStyle(
                              theme.textTheme.titleMedium?.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color:
                                    widget.metrics[i].valueColor ??
                                    theme.colorScheme.onSurface,
                              ),
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (canExpand) ...[
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (widget.stackedSegments != null &&
              widget.stackedSegments!.isNotEmpty) ...[
            const SizedBox(height: 8),
            _StackedProportionalBar(segments: widget.stackedSegments!),
          ] else if (widget.progress != null) ...[
            const SizedBox(height: 8),
            AppProgressBar(
              value: widget.progress!,
              height: 4,
              color: widget.progressColor,
            ),
          ],
          if (canExpand)
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 200),
              firstCurve: Curves.easeOutCubic,
              secondCurve: Curves.easeOutCubic,
              sizeCurve: Curves.easeOutCubic,
              crossFadeState: _expanded
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox.shrink(),
              secondChild: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Divider(height: 0.75, thickness: 0.75, color: borderColor),
                    const SizedBox(height: 8),
                    widget.expandedContent!,
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    return Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(kCompactSurfaceRadius),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kCompactSurfaceRadius - 1),
        child: canExpand
            ? Semantics(
                button: true,
                expanded: _expanded,
                label: widget.headlineLabel,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: body,
                  ),
                ),
              )
            : body,
      ),
    );
  }
}

class _StackedProportionalBar extends StatelessWidget {
  final List<StackedBarSegment> segments;

  const _StackedProportionalBar({required this.segments});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = segments.fold<double>(
      0.0,
      (sum, s) => sum + (s.fraction > 0 ? s.fraction : 0.0),
    );
    final scale = total > 1.0 ? 1.0 / total : 1.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        return Container(
          height: 5,
          width: double.infinity,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              for (final seg in segments)
                if (seg.fraction > 0)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    width: (maxW * seg.fraction * scale).clamp(0.0, maxW),
                    height: 5,
                    color: seg.color,
                  ),
            ],
          ),
        );
      },
    );
  }
}

/// A single actionable item inside [CollapsibleAttentionPill].
class AttentionPillRow {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool isError;

  const AttentionPillRow({
    required this.message,
    this.actionLabel,
    this.onAction,
    this.isError = false,
  });
}

/// Single 36dp calm status pill replacing stacked warning banners:
/// - Hidden (`SizedBox.shrink`) when empty and no opportunity message.
/// - Calm mint opportunity pill when [items] is empty and [opportunityMessage] is set.
/// - Collapsible warm-amber review pill with 1-tap action rows when [items] is non-empty.
class CollapsibleAttentionPill extends StatefulWidget {
  final List<AttentionPillRow> items;
  final String? collapsedLabel;
  final String? opportunityMessage;
  final String? opportunityActionLabel;
  final VoidCallback? onOpportunityTap;
  final IconData opportunityIcon;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry margin;

  const CollapsibleAttentionPill({
    super.key,
    this.items = const [],
    this.collapsedLabel,
    this.opportunityMessage,
    this.opportunityActionLabel,
    this.onOpportunityTap,
    this.opportunityIcon = Icons.auto_awesome_rounded,
    this.initiallyExpanded = false,
    this.margin = EdgeInsets.zero,
  });

  @override
  State<CollapsibleAttentionPill> createState() =>
      _CollapsibleAttentionPillState();
}

class _CollapsibleAttentionPillState extends State<CollapsibleAttentionPill> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;

    // State 0: Balanced & on track -> 0dp
    if (widget.items.isEmpty && widget.opportunityMessage == null) {
      return const SizedBox.shrink();
    }

    // State 1: Opportunity pill only (calm mint, never alarming amber)
    if (widget.items.isEmpty && widget.opportunityMessage != null) {
      final fg = theme.colorScheme.onPrimaryContainer;
      final bg = theme.colorScheme.primaryContainer;
      return Container(
        margin: widget.margin,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.22),
          ),
        ),
        child: Semantics(
          button: widget.onOpportunityTap != null,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onOpportunityTap,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(widget.opportunityIcon, size: 16, color: fg),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.opportunityMessage!,
                          style: tabularAmountStyle(
                            theme.textTheme.bodySmall?.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.opportunityActionLabel != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          widget.opportunityActionLabel!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // State 2: 1+ real attention items -> warm amber collapsible pill
    final fg = fin.warning;
    final bg = fin.warningContainer;
    final headerText =
        widget.collapsedLabel ??
        '${widget.items.length} ${widget.items.length == 1 ? 'item' : 'items'} to review';

    return Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.28)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                expanded: _expanded,
                label: headerText,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => setState(() => _expanded = !_expanded),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 40),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: fg,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                headerText,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: fg,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            AnimatedRotation(
                              turns: _expanded ? 0.5 : 0.0,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_expanded) ...[
                Divider(
                  height: 0.75,
                  thickness: 0.75,
                  color: fg.withValues(alpha: 0.2),
                ),
                for (var i = 0; i < widget.items.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 0.75,
                      thickness: 0.75,
                      indent: 12,
                      endIndent: 12,
                      color: fg.withValues(alpha: 0.14),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.items[i].isError ? fin.negative : fg,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.items[i].message,
                            style: tabularAmountStyle(
                              theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.items[i].actionLabel != null &&
                            widget.items[i].onAction != null) ...[
                          const SizedBox(width: 6),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: const Size(44, 36),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              foregroundColor: widget.items[i].isError
                                  ? fin.negative
                                  : fg,
                            ),
                            onPressed: widget.items[i].onAction,
                            child: Text(
                              widget.items[i].actionLabel!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Descriptor for a single tab inside [CompactSegmentedBar].
class CompactSegment<T> {
  final T value;
  final String label;

  const CompactSegment({required this.value, required this.label});
}

/// Clean 34dp pill-track segmented control for Report tabs and inline filters.
class CompactSegmentedBar<T> extends StatelessWidget {
  final List<CompactSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  const CompactSegmentedBar({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = theme.colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.8 : 0.7,
    );

    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: borderColor, width: 0.75),
      ),
      child: Row(
        children: segments.map((seg) {
          final isSelected = seg.value == selected;
          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: seg.label,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (!isSelected) onChanged(seg.value);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? theme.colorScheme.surfaceContainerLow
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: isSelected
                        ? Border.all(color: borderColor, width: 0.75)
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      seg.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Compact 38-42dp period switcher bar with prev/next arrows, tappable label,
/// and active/closed status pill.
class PeriodSwitcherBar extends StatelessWidget {
  final String label;
  final bool isClosed;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onTapPeriod;

  const PeriodSwitcherBar({
    super.key,
    required this.label,
    required this.isClosed,
    this.onPrevious,
    this.onNext,
    this.onTapPeriod,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = theme.colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.85 : 0.75,
    );

    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
            tooltip: 'Previous period',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          ),
          Expanded(
            child: InkWell(
              onTap: onTapPeriod,
              borderRadius: BorderRadius.circular(8),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        style: tabularAmountStyle(
                          theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    StatusPill(
                      label: isClosed ? 'Closed' : 'Active',
                      color: isClosed
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.primary,
                      backgroundColor: isClosed
                          ? theme.colorScheme.surfaceContainer
                          : theme.colorScheme.primaryContainer,
                    ),
                    if (onTapPeriod != null) ...[
                      const SizedBox(width: 2),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
            tooltip: 'Next period',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Existing Exported Widgets (Preserved with Tightened Mobile Spacing)
// ============================================================================

/// Primary grouped surface card with crisp flat hairline border.
class CompactSectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  const CompactSectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(kCompactSurfaceRadius),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.85 : 0.75,
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kCompactSurfaceRadius - 1),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Individual item surface card with refined flat hairline border.
class CompactItemCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Color? backgroundColor;

  const CompactItemCard({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 8),
    this.onTap,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final itemBg = backgroundColor ?? theme.colorScheme.surfaceContainerLow;
    final content = ListTileTheme.merge(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      minVerticalPadding: 4,
      child: child,
    );

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: itemBg,
        borderRadius: BorderRadius.circular(kCompactSurfaceRadius),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.8 : 0.75,
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kCompactSurfaceRadius - 1),
        child: onTap != null
            ? Material(
                color: Colors.transparent,
                child: InkWell(onTap: onTap, child: content),
              )
            : content,
      ),
    );
  }
}

/// Inner row container used inside a [CompactSectionCard].
class CompactSubItemTile extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const CompactSubItemTile({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.only(bottom: 6),
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: onTap != null
            ? Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(padding: padding, child: child),
                ),
              )
            : Padding(padding: padding, child: child),
      ),
    );
  }
}

class CompactSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const CompactSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 6, 2, 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: compactSectionTitleStyle(context)),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(subtitle!, style: compactMutedStyle(context)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

class CompactEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final Color? accentColor;

  const CompactEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accentColor ?? theme.colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 24, color: color),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: 4),
              Text(
                message!,
                style: compactMutedStyle(context),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 12), action!],
          ],
        ),
      ),
    );
  }
}

class CompactStateBanner extends StatelessWidget {
  final String message;
  final IconData icon;
  final Color? color;
  final Widget? trailing;

  const CompactStateBanner({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.color,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bannerColor = color ?? theme.colorScheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bannerColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: bannerColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: bannerColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: bannerColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
  }
}

/// Soft tinted rounded icon badge for categories, transactions, funds, and liabilities.
class CategoryIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color? backgroundColor;
  final double size;
  final double iconSize;

  const CategoryIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.backgroundColor,
    this.size = 32,
    this.iconSize = 16,
  });

  @override
  Widget build(BuildContext context) {
    final radius = (size * 0.28).clamp(8.0, 12.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, size: iconSize, color: color),
    );
  }
}

/// Compact pill badge for statuses ("On pace", "Focus", "Min met", "Reached").
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final Color? backgroundColor;
  final IconData? icon;

  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.backgroundColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Smooth rounded linear progress hairline.
class AppProgressBar extends StatelessWidget {
  final double value;
  final Color? color;
  final Color? trackColor;
  final double height;

  const AppProgressBar({
    super.key,
    required this.value,
    this.color,
    this.trackColor,
    this.height = 4,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clamped = value.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final fillWidth = constraints.maxWidth * clamped;
        return Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: trackColor ?? theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.centerLeft,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            height: height,
            width: fillWidth,
            decoration: BoxDecoration(
              color: color ?? theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        );
      },
    );
  }
}

/// Legacy summary hero banner preserved for compatibility during Wave 2 migration.
class ModuleSummaryHeroCard extends StatelessWidget {
  final String label;
  final String primaryValue;
  final String? secondaryLabel;
  final String? secondaryValue;
  final double progress;
  final String progressCaptionLeft;
  final String progressCaptionRight;
  final IconData icon;
  final Color? accentStart;
  final Color? accentEnd;

  const ModuleSummaryHeroCard({
    super.key,
    required this.label,
    required this.primaryValue,
    this.secondaryLabel,
    this.secondaryValue,
    required this.progress,
    required this.progressCaptionLeft,
    required this.progressCaptionRight,
    required this.icon,
    this.accentStart,
    this.accentEnd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final start = accentStart ?? fin.heroStart;
    final end = accentEnd ?? fin.heroEnd;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [start, end],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: fin.onHero, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: fin.onHeroMuted,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      primaryValue,
                      style: tabularAmountStyle(
                        theme.textTheme.headlineSmall?.copyWith(
                          color: fin.onHero,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (secondaryLabel != null && secondaryValue != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      secondaryLabel!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: fin.onHeroMuted,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      secondaryValue!,
                      style: tabularAmountStyle(
                        theme.textTheme.titleMedium?.copyWith(
                          color: fin.onHero,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          AppProgressBar(
            value: progress,
            height: 5,
            color: Colors.white,
            trackColor: Colors.white.withValues(alpha: 0.22),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  progressCaptionLeft,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fin.onHeroMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                progressCaptionRight,
                style: tabularAmountStyle(
                  theme.textTheme.labelSmall?.copyWith(
                    color: fin.onHero,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
