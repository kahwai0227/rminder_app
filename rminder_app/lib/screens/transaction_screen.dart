import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../main.dart' show buildGlobalAppBarActions;
import '../models/models.dart' as models;
import '../providers/app_state.dart';
import '../services/notification_capture_service.dart';
import '../services/transaction_notification_parser.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/compact_cards.dart';
import '../widgets/detected_transaction_sheet.dart';
import '../widgets/sheets/transaction_filter_sheet.dart';
import '../widgets/sheets/transaction_form_sheet.dart';
import 'notification_capture_screen.dart';

sealed class _LedgerEntry {
  const _LedgerEntry();
}

class _DayHeaderEntry extends _LedgerEntry {
  final DateTime date;
  final double dayNetTotal;

  const _DayHeaderEntry({required this.date, required this.dayNetTotal});
}

class _TxnRowEntry extends _LedgerEntry {
  final models.Transaction txn;
  final bool isFirstInGroup;
  final bool isLastInGroup;

  const _TxnRowEntry({
    required this.txn,
    required this.isFirstInGroup,
    required this.isLastInGroup,
  });
}

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key});

  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  final ScrollController _scrollController = ScrollController();
  TransactionFilterState _filter = TransactionFilterState.empty;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  TransactionFilterState _effectiveFilter(AppState state) {
    if (_filter.categoryId != null &&
        !state.categoryById.containsKey(_filter.categoryId)) {
      return _filter.copyWith(clearCategoryId: true);
    }
    return _filter;
  }

  Future<void> _openFilters(AppState state) async {
    final updated = await showTransactionFilterSheet(
      context,
      initialFilter: _effectiveFilter(state),
    );
    if (updated != null && mounted) {
      setState(() => _filter = updated);
    }
  }

  void _clearFilters() {
    setState(() => _filter = TransactionFilterState.empty);
  }

  double _signedLedgerValue(AppState state, models.Transaction txn) {
    if (state.fundCategoryIds.contains(txn.categoryId)) {
      return txn.amount;
    }
    return -txn.amount;
  }

  List<_LedgerEntry> _buildFlattenedEntries(
    AppState state,
    List<models.Transaction> filtered,
  ) {
    final sorted = List<models.Transaction>.from(filtered)
      ..sort((a, b) {
        final d = b.date.compareTo(a.date);
        if (d != 0) return d;
        return (b.id ?? -1).compareTo(a.id ?? -1);
      });

    final orderedDates = <DateTime>[];
    final byDate = <DateTime, List<models.Transaction>>{};
    for (final t in sorted) {
      final day = AppFormatters.dateOnly(t.date);
      final list = byDate[day];
      if (list == null) {
        orderedDates.add(day);
        byDate[day] = [t];
      } else {
        list.add(t);
      }
    }

    final entries = <_LedgerEntry>[];
    for (final day in orderedDates) {
      final dayTxns = byDate[day]!;
      double dayNet = 0.0;
      for (final t in dayTxns) {
        dayNet += _signedLedgerValue(state, t);
      }
      entries.add(_DayHeaderEntry(date: day, dayNetTotal: dayNet));
      for (var i = 0; i < dayTxns.length; i++) {
        entries.add(
          _TxnRowEntry(
            txn: dayTxns[i],
            isFirstInGroup: i == 0,
            isLastInGroup: i == dayTxns.length - 1,
          ),
        );
      }
    }
    return entries;
  }

  Widget _buildSummaryBar(
    BuildContext context,
    int count,
    double netTotal,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final netStr = AppFormatters.formatSigned(
      netTotal,
      currencyCode: currencyCode,
      forcePlus: true,
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 320.0;
            return Row(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxW * 0.32),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Activity',
                      style: compactSectionTitleStyle(context),
                      maxLines: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '• $count ${count == 1 ? 'transaction' : 'transactions'}',
                    style: tabularAmountStyle(compactMutedStyle(context)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxW * 0.45),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Net $netStr',
                      style: tabularAmountStyle(
                        theme.textTheme.labelMedium?.copyWith(
                          color: netTotal > 0.005
                              ? fin.positive
                              : theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPendingCapturePill(BuildContext context, String currencyCode) {
    return ValueListenableBuilder<List<DetectedTransaction>>(
      valueListenable: NotificationCaptureService.instance.pendingTransactions,
      builder: (context, pending, _) {
        if (pending.isEmpty) return const SizedBox.shrink();
        final count = pending.length;
        final latest = pending.first;
        final message = count == 1
            ? '1 payment ready to log (${AppFormatters.formatAmount(latest.amount, currencyCode: currencyCode)})'
            : '$count payments ready to log';

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: CollapsibleAttentionPill(
            opportunityIcon: Icons.notifications_active_outlined,
            opportunityMessage: message,
            opportunityActionLabel: count == 1 ? 'Log →' : 'Review →',
            onOpportunityTap: () {
              if (count == 1) {
                showRecordDetectedTransactionSheet(context, latest);
              } else {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const NotificationCaptureScreen(),
                  ),
                );
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildActiveFilterChips(
    BuildContext context,
    AppState state,
    TransactionFilterState filter,
  ) {
    final currencyCode = state.currencyCode;
    final chips = <Widget>[];

    if (filter.categoryId != null) {
      final catName = state.categoryById[filter.categoryId!]?.name;
      if (catName != null) {
        chips.add(
          InputChip(
            label: Text(catName),
            visualDensity: VisualDensity.compact,
            onDeleted: () => setState(
              () => _filter = filter.copyWith(clearCategoryId: true),
            ),
          ),
        );
      }
    }

    if (filter.hideDebt) {
      chips.add(
        InputChip(
          label: const Text('Hide debt'),
          visualDensity: VisualDensity.compact,
          onDeleted: () =>
              setState(() => _filter = filter.copyWith(hideDebt: false)),
        ),
      );
    }

    if (filter.dateMode == TransactionDateFilterMode.day &&
        filter.singleDate != null) {
      chips.add(
        InputChip(
          label: Text(AppFormatters.formatShortDate(filter.singleDate!)),
          visualDensity: VisualDensity.compact,
          onDeleted: () =>
              setState(() => _filter = filter.copyWith(clearDate: true)),
        ),
      );
    } else if (filter.dateMode == TransactionDateFilterMode.range &&
        filter.startDate != null &&
        filter.endDate != null) {
      chips.add(
        InputChip(
          label: Text(
            '${AppFormatters.formatShortDate(filter.startDate!)} – ${AppFormatters.formatShortDate(filter.endDate!)}',
          ),
          visualDensity: VisualDensity.compact,
          onDeleted: () =>
              setState(() => _filter = filter.copyWith(clearDate: true)),
        ),
      );
    } else if (filter.dateMode == TransactionDateFilterMode.month &&
        filter.monthDate != null) {
      chips.add(
        InputChip(
          label: Text(AppFormatters.formatMonthYear(filter.monthDate!)),
          visualDensity: VisualDensity.compact,
          onDeleted: () =>
              setState(() => _filter = filter.copyWith(clearDate: true)),
        ),
      );
    }

    if (filter.minAmount != null || filter.maxAmount != null) {
      final minLabel = filter.minAmount != null
          ? AppFormatters.formatAmount(
              filter.minAmount!,
              currencyCode: currencyCode,
              decimals: 0,
            )
          : '0';
      final maxLabel = filter.maxAmount != null
          ? AppFormatters.formatAmount(
              filter.maxAmount!,
              currencyCode: currencyCode,
              decimals: 0,
            )
          : '∞';
      chips.add(
        InputChip(
          label: Text('$minLabel – $maxLabel'),
          visualDensity: VisualDensity.compact,
          onDeleted: () =>
              setState(() => _filter = filter.copyWith(clearAmount: true)),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final chip in chips)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: chip,
                    ),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: _clearFilters,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  Widget _buildDayHeader(
    BuildContext context,
    _DayHeaderEntry entry,
    String currencyCode,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final totalStr = AppFormatters.formatSigned(
      entry.dayNetTotal,
      currencyCode: currencyCode,
      forcePlus: true,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              AppFormatters.formatFriendlyDate(entry.date).toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            totalStr,
            style: tabularAmountStyle(
              theme.textTheme.labelMedium?.copyWith(
                color: entry.dayNetTotal > 0.005
                    ? fin.positive
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLedgerRow(
    BuildContext context,
    AppState state,
    _TxnRowEntry entry,
  ) {
    final theme = Theme.of(context);
    final fin = context.financeColors;
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = theme.colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.85 : 0.75,
    );

    final txn = entry.txn;
    final catName = state.categoryById[txn.categoryId]?.name ?? 'Unknown';
    final isDebt = state.debtCategoryIds.contains(txn.categoryId);
    final isFund = state.fundCategoryIds.contains(txn.categoryId);

    final IconData icon;
    final Color iconColor;
    final Color iconBg;
    String? pillLabel;
    Color? pillColor;
    Color? pillBg;

    if (isDebt) {
      final isPos = txn.amount >= 0;
      icon = Icons.credit_card_outlined;
      iconColor = isPos ? fin.debt : fin.negative;
      iconBg = isPos ? fin.debtContainer : fin.negativeContainer;
      pillLabel = 'Debt';
      pillColor = iconColor;
      pillBg = iconBg;
    } else if (isFund) {
      final isWithdrawal = txn.amount < 0;
      icon = Icons.savings_outlined;
      iconColor = isWithdrawal ? fin.warning : fin.savings;
      iconBg = isWithdrawal ? fin.warningContainer : fin.savingsContainer;
      pillLabel = isWithdrawal ? 'Withdrawal' : 'Savings';
      pillColor = iconColor;
      pillBg = iconBg;
    } else {
      // Regular expense: calm neutral badge, NO repetitive orange "Expense" pill
      icon = Icons.shopping_bag_outlined;
      iconColor = fin.expense;
      iconBg = fin.expenseContainer;
    }

    final signedVal = _signedLedgerValue(state, txn);
    final amountStr = AppFormatters.formatSigned(
      signedVal,
      currencyCode: state.currencyCode,
      forcePlus: signedVal > 0.005,
    );
    final amountColor = signedVal > 0.005
        ? fin.positive
        : theme.colorScheme.onSurface;

    final noteText = txn.note?.trim() ?? '';
    final hasClockTime = txn.date.hour != 0 || txn.date.minute != 0;
    final timeStr = hasClockTime
        ? '${txn.date.hour.toString().padLeft(2, '0')}:${txn.date.minute.toString().padLeft(2, '0')}'
        : '';

    Widget? subtitleWidget;
    String? subtitleText;
    if (pillLabel != null) {
      final trailingNote = noteText.isNotEmpty ? noteText : timeStr;
      subtitleWidget = Row(
        children: [
          StatusPill(
            label: pillLabel,
            color: pillColor!,
            backgroundColor: pillBg,
          ),
          if (trailingNote.isNotEmpty) ...[
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                trailingNote,
                style: compactMutedStyle(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      );
    } else if (noteText.isNotEmpty && timeStr.isNotEmpty) {
      subtitleText = '$noteText · $timeStr';
    } else if (noteText.isNotEmpty) {
      subtitleText = noteText;
    } else if (timeStr.isNotEmpty) {
      subtitleText = timeStr;
    }

    final topRadius = entry.isFirstInGroup
        ? const Radius.circular(kCompactSurfaceRadius)
        : Radius.zero;
    final bottomRadius = entry.isLastInGroup
        ? const Radius.circular(kCompactSurfaceRadius)
        : Radius.zero;
    final borderRadius = BorderRadius.vertical(
      top: topRadius,
      bottom: bottomRadius,
    );

    return Container(
      margin: EdgeInsets.only(bottom: entry.isLastInGroup ? 2 : 0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: borderRadius,
        border: Border(
          left: BorderSide(color: borderColor, width: 1),
          right: BorderSide(color: borderColor, width: 1),
          top: entry.isFirstInGroup
              ? BorderSide(color: borderColor, width: 1)
              : BorderSide.none,
          bottom: entry.isLastInGroup
              ? BorderSide(color: borderColor, width: 1)
              : BorderSide.none,
        ),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!entry.isFirstInGroup)
              Divider(
                height: 0.75,
                thickness: 0.75,
                indent: 54,
                endIndent: 12,
                color: borderColor,
              ),
            CompactListRow(
              icon: icon,
              iconColor: iconColor,
              iconBackgroundColor: iconBg,
              title: catName,
              subtitle: subtitleText,
              subtitleWidget: subtitleWidget,
              trailingPrimary: amountStr,
              trailingPrimaryColor: amountColor,
              onTap: () => showTransactionFormSheet(context, existing: txn),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Selector<
      AppState,
      ({bool isLoading, int dataVersion, String currencyCode, bool hasCats})
    >(
      selector: (_, s) => (
        isLoading: s.isLoading,
        dataVersion: s.dataVersion,
        currencyCode: s.currencyCode,
        hasCats: s.categories.isNotEmpty,
      ),
      builder: (context, slice, _) {
        final appState = Provider.of<AppState>(context, listen: false);
        final activeFilter = _effectiveFilter(appState);
        final filteredTxns = activeFilter.apply(
          transactions: appState.transactions,
          debtCategoryIds: appState.debtCategoryIds,
        );
        final filterCount = activeFilter.activeCount;
        final entries = _buildFlattenedEntries(appState, filteredTxns);
        double netTotal = 0.0;
        for (final t in filteredTxns) {
          netTotal += _signedLedgerValue(appState, t);
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Transactions'),
            actions: [
              ValueListenableBuilder<List<DetectedTransaction>>(
                valueListenable:
                    NotificationCaptureService.instance.pendingTransactions,
                builder: (context, pending, _) => IconButton(
                  tooltip: 'Auto-capture (TnG / Bank)',
                  icon: Badge(
                    isLabelVisible: pending.isNotEmpty,
                    label: Text('${pending.length}'),
                    child: const Icon(Icons.notifications_active_outlined),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const NotificationCaptureScreen(),
                      ),
                    );
                  },
                ),
              ),
              IconButton(
                tooltip: 'Filter transactions',
                icon: Badge(
                  isLabelVisible: filterCount > 0,
                  label: Text('$filterCount'),
                  child: const Icon(Icons.tune_rounded),
                ),
                onPressed: () => _openFilters(appState),
              ),
              ...buildGlobalAppBarActions(context),
            ],
          ),
          floatingActionButton: !slice.hasCats
              ? null
              : SizedBox(
                  height: 44,
                  child: FloatingActionButton.extended(
                    heroTag: 'txns_quick_log_fab',
                    onPressed: () => showTransactionFormSheet(context),
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: const Text('Log'),
                  ),
                ),
          body: slice.isLoading
              ? const Center(child: CircularProgressIndicator())
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildSummaryBar(
                        context,
                        filteredTxns.length,
                        netTotal,
                        slice.currencyCode,
                      ),
                      const SizedBox(height: 4),
                      _buildPendingCapturePill(context, slice.currencyCode),
                      if (filterCount > 0)
                        _buildActiveFilterChips(
                          context,
                          appState,
                          activeFilter,
                        ),
                      Expanded(
                        child: !slice.hasCats
                            ? const CompactEmptyState(
                                icon: Icons.category_outlined,
                                title: 'No categories available',
                                message:
                                    'Create a budget category in the Budget tab first, then log transactions here.',
                              )
                            : entries.isEmpty
                            ? CompactEmptyState(
                                icon: Icons.receipt_long_outlined,
                                title: filterCount > 0
                                    ? 'No matching transactions'
                                    : 'No transactions yet',
                                message: filterCount > 0
                                    ? 'Try clearing or adjusting your active filters.'
                                    : 'Tap + Log below to record your first expense, payment, or contribution.',
                                action: filterCount > 0
                                    ? OutlinedButton(
                                        onPressed: _clearFilters,
                                        child: const Text('Clear filters'),
                                      )
                                    : null,
                              )
                            : Scrollbar(
                                controller: _scrollController,
                                child: ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.only(bottom: 84),
                                  itemCount: entries.length,
                                  itemBuilder: (context, index) {
                                    final entry = entries[index];
                                    return switch (entry) {
                                      _DayHeaderEntry() => _buildDayHeader(
                                        context,
                                        entry,
                                        slice.currencyCode,
                                      ),
                                      _TxnRowEntry() => _buildLedgerRow(
                                        context,
                                        appState,
                                        entry,
                                      ),
                                    };
                                  },
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
