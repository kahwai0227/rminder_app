import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../db/rminder_database.dart';
import '../main.dart' show TabSwitcher;
import '../models/models.dart' as models;
import '../providers/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/mutation_error_message.dart';
import 'navigation_service.dart';
import 'overview_metrics_service.dart';

enum PeriodCloseAction {
  none,
  carryIncome,
  carryByCategory,
  payDebt,
  contributeFund,
}

/// Service to close the active budgeting period from any page without relying
/// on the internal state of `ReportingPage`.
class PeriodService {
  PeriodService._();

  static DateTime _truncate(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Close the currently active period. Shows dialogs/snackbars for user choices.
  static Future<void> closeActivePeriod(
    BuildContext context, {
    VoidCallback? onGoToLiabilities,
  }) async {
    try {
      // Capture caller's TabSwitcher before resolving root navigator context
      // (TabSwitcher lives inside MainScreen below MaterialApp's Navigator).
      final callerTabSwitcher = TabSwitcher.of(context);
      final ctx =
          NavigationService.instance.navigatorKey.currentContext ?? context;

      final db = RMinderDatabase.instance;
      final currencyCode =
          await db.getSetting('currency_code') ??
          AppFormatters.defaultCurrencyCode;

      final activeStart = await db.getActivePeriodStart();
      final periodStart = activeStart ?? _truncate(DateTime.now());
      final periodLabel =
          '${AppFormatters.monthName(periodStart.month)} ${periodStart.year}';

      final alreadyClosed = await db.isMonthClosed(periodStart);
      if (alreadyClosed) {
        if (ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(content: Text('$periodLabel is already closed.')),
          );
        }
        return;
      }

      // Prevent closing on the very first day of a new active period.
      final todayOnly = _truncate(DateTime.now());
      if (AppFormatters.sameDay(todayOnly, periodStart)) {
        if (ctx.mounted) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            const SnackBar(
              content: Text(
                'You can\'t close a period on its start day. Try again tomorrow.',
              ),
            ),
          );
        }
        return;
      }

      // Load current data required for closing logic.
      final categories = await db.getCategories();
      final transactions = await db.getTransactions();
      final liabilities = await db.getAllLiabilities();
      final sinkingFunds = await db.getSinkingFunds();
      final incomeSources = await db.getIncomeSources();

      // Active (non-archived) liabilities only for minimum payment requirement.
      final activeLiabilities = liabilities
          .where((l) => !l.isArchived)
          .toList();

      double paidThisMonthFor(models.Liability liab) {
        double total = 0;
        final start = periodStart;
        final endExclusive = _truncate(
          DateTime.now(),
        ).add(const Duration(days: 1));
        for (final t in transactions) {
          if (t.amount <= 0) continue;
          if (t.categoryId == liab.budgetCategoryId &&
              !t.date.isBefore(start) &&
              t.date.isBefore(endExclusive)) {
            final note = t.note;
            if (note != null &&
                note.startsWith('Period close ') &&
                t.date.isAtSameMomentAs(start)) {
              continue;
            }
            total += t.amount;
          }
        }
        return total;
      }

      // Check minimum payments.
      final List<Map<String, dynamic>> minShortfalls = [];
      for (final liab in activeLiabilities) {
        final paid = paidThisMonthFor(liab);
        final remaining = liab.planned - paid;
        if (remaining > 0.01) {
          minShortfalls.add({'name': liab.name, 'remaining': remaining});
        }
      }
      if (minShortfalls.isNotEmpty) {
        if (!ctx.mounted) return;
        await showDialog<void>(
          context: ctx,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Minimum payments required'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Before closing $periodLabel, please complete the minimum payments:',
                ),
                const SizedBox(height: 8),
                ...minShortfalls.map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• ${m['name']}: ${AppFormatters.formatAmount(m['remaining'] as double, currencyCode: currencyCode)} remaining',
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Close'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogCtx);
                  if (onGoToLiabilities != null) {
                    onGoToLiabilities();
                  } else {
                    (callerTabSwitcher ?? TabSwitcher.of(ctx))?.switchTo(3);
                  }
                },
                child: const Text('Go to Liabilities'),
              ),
            ],
          ),
        );
        return;
      }

      // Compute unspent leftover across non-debt / non-fund categories.
      final debtCategoryIds = liabilities
          .map((l) => l.budgetCategoryId)
          .toSet();
      final fundCategoryIds = sinkingFunds
          .where((f) => f.budgetCategoryId != null)
          .map((f) => f.budgetCategoryId!)
          .toSet();
      final excluded = {...debtCategoryIds, ...fundCategoryIds};
      final Map<int, double> spentByCategory = {};
      final periodEndExclusive = _truncate(
        DateTime.now(),
      ).add(const Duration(days: 1));
      for (final txn in transactions) {
        if (!txn.date.isBefore(periodStart) &&
            txn.date.isBefore(periodEndExclusive)) {
          if (excluded.contains(txn.categoryId)) continue;
          spentByCategory.update(
            txn.categoryId,
            (v) => v + txn.amount,
            ifAbsent: () => txn.amount,
          );
        }
      }
      final regularCats = categories
          .where((c) => c.id != null && c.inBudget && !excluded.contains(c.id))
          .toList();
      final Map<models.BudgetCategory, double> leftoverByCat = {
        for (final c in regularCats)
          c: (c.budgetLimit - (spentByCategory[c.id] ?? 0)).clamp(
            0,
            double.infinity,
          ),
      };
      final totalLeftover = leftoverByCat.values.fold<double>(
        0,
        (s, v) => s + v,
      );
      final overages = <Map<String, dynamic>>[];
      for (final c in regularCats) {
        final spent = spentByCategory[c.id] ?? 0.0;
        final over = spent - c.budgetLimit;
        if (over > 0.01) {
          overages.add({'name': c.name, 'amount': over});
        }
      }
      final totalOverage = overages.fold<double>(
        0.0,
        (sum, item) => sum + (item['amount'] as double),
      );

      // Default action: if there's leftover, suggest carrying as income; else just close.
      PeriodCloseAction mode = totalLeftover > 0
          ? PeriodCloseAction.carryIncome
          : PeriodCloseAction.none;
      models.Liability? selectedLiab = activeLiabilities.isNotEmpty
          ? activeLiabilities.first
          : null;
      final fundChoices = sinkingFunds
          .where((f) => f.budgetCategoryId != null)
          .toList();
      models.SinkingFund? selectedFund = fundChoices.isNotEmpty
          ? fundChoices.first
          : null;
      bool acknowledgedCloseOnlyWithLeftover = false;
      bool acknowledgedOverages = overages.isEmpty;

      final formattedLeftover = AppFormatters.formatAmount(
        totalLeftover,
        currencyCode: currencyCode,
      );
      final formattedOverage = AppFormatters.formatAmount(
        totalOverage,
        currencyCode: currencyCode,
      );

      if (!ctx.mounted) return;
      final confirmed = await showDialog<bool>(
        context: ctx,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setLocal) {
            final theme = Theme.of(dialogCtx);
            final fin = dialogCtx.financeColors;
            return AlertDialog(
              title: const Text('Close Period'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 640,
                  maxHeight: 600,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(periodLabel, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      if (totalLeftover > 0.01) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: fin.positiveContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Nice work! You finished $formattedLeftover under budget. Choose where this win goes:',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: fin.positive,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ] else ...[
                        Text(
                          'Unspent: $formattedLeftover',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                      if (overages.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: fin.warningContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${overages.length} ${overages.length == 1 ? 'category' : 'categories'} went $formattedOverage over plan — your next period starts fresh.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: fin.warning,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              ...overages
                                  .take(3)
                                  .map(
                                    (o) => Text(
                                      '• ${o['name']}: ${AppFormatters.formatAmount(o['amount'] as double, currencyCode: currencyCode)} over',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                        CheckboxListTile(
                          value: acknowledgedOverages,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Ready to close and start fresh'),
                          onChanged: (checked) {
                            setLocal(() {
                              acknowledgedOverages = checked ?? false;
                            });
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      RadioGroup<PeriodCloseAction>(
                        groupValue: mode,
                        onChanged: (v) {
                          if (v != null) {
                            setLocal(() {
                              mode = v;
                              if (mode != PeriodCloseAction.none) {
                                acknowledgedCloseOnlyWithLeftover = false;
                              }
                            });
                          }
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const RadioListTile<PeriodCloseAction>(
                              value: PeriodCloseAction.none,
                              title: Text('Close only'),
                            ),
                            RadioListTile<PeriodCloseAction>(
                              value: PeriodCloseAction.carryIncome,
                              enabled: totalLeftover > 0,
                              title: const Text('Carry as income'),
                            ),
                            RadioListTile<PeriodCloseAction>(
                              value: PeriodCloseAction.carryByCategory,
                              enabled: totalLeftover > 0,
                              title: const Text('Carry by category'),
                            ),
                            RadioListTile<PeriodCloseAction>(
                              value: PeriodCloseAction.payDebt,
                              enabled:
                                  activeLiabilities.isNotEmpty &&
                                  totalLeftover > 0,
                              title: const Text('Pay debt'),
                              subtitle: activeLiabilities.isEmpty
                                  ? null
                                  : DropdownButton<models.Liability>(
                                      value: selectedLiab,
                                      isExpanded: true,
                                      items: [
                                        for (final l in activeLiabilities)
                                          DropdownMenuItem(
                                            value: l,
                                            child: Text(l.name),
                                          ),
                                      ],
                                      onChanged: (v) =>
                                          setLocal(() => selectedLiab = v),
                                    ),
                            ),
                            RadioListTile<PeriodCloseAction>(
                              value: PeriodCloseAction.contributeFund,
                              enabled:
                                  fundChoices.isNotEmpty && totalLeftover > 0,
                              title: const Text('Contribute to fund'),
                              subtitle: fundChoices.isEmpty
                                  ? null
                                  : DropdownButton<models.SinkingFund>(
                                      value: selectedFund,
                                      isExpanded: true,
                                      items: [
                                        for (final f in fundChoices)
                                          DropdownMenuItem(
                                            value: f,
                                            child: Text(f.name),
                                          ),
                                      ],
                                      onChanged: (v) =>
                                          setLocal(() => selectedFund = v),
                                    ),
                            ),
                          ],
                        ),
                      ),
                      if (requiresExplicitUnallocatedAcknowledgement(
                        unallocated: totalLeftover,
                        closeOnlySelected: mode == PeriodCloseAction.none,
                      )) ...[
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          value: acknowledgedCloseOnlyWithLeftover,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Close without rolling over the unspent amount',
                          ),
                          onChanged: (checked) {
                            setLocal(() {
                              acknowledgedCloseOnlyWithLeftover =
                                  checked ?? false;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed:
                      requiresExplicitUnallocatedAcknowledgement(
                            unallocated: totalLeftover,
                            closeOnlySelected: mode == PeriodCloseAction.none,
                          ) &&
                          !acknowledgedCloseOnlyWithLeftover
                      ? null
                      : (!acknowledgedOverages)
                      ? null
                      : () => Navigator.pop(dialogCtx, true),
                  child: const Text('Confirm'),
                ),
              ],
            );
          },
        ),
      );
      if (confirmed != true) return;

      // Determine closed period end using the actual close timestamp (with time)
      final closeAt = DateTime.now();
      final endExclusive = closeAt.add(const Duration(microseconds: 1));

      // Snapshot spending per category (positive expenses only) for the closed period
      final Map<int, double> spentAllCats = {};
      for (final t in transactions) {
        if (!t.date.isBefore(periodStart) &&
            t.date.isBefore(endExclusive) &&
            t.amount > 0) {
          spentAllCats.update(
            t.categoryId,
            (v) => v + t.amount,
            ifAbsent: () => t.amount,
          );
        }
      }
      // Snapshot liabilities: planned vs paid (payments are positive amounts against liability category)
      final Map<int, double> paidByLiabilityId = {};
      for (final l in liabilities) {
        if (l.id == null) continue;
        double paid = 0;
        for (final t in transactions) {
          if (t.categoryId == l.budgetCategoryId &&
              !t.date.isBefore(periodStart) &&
              t.date.isBefore(endExclusive) &&
              t.amount > 0) {
            paid += t.amount;
          }
        }
        paidByLiabilityId[l.id!] = paid;
      }
      // Snapshot funds: planned monthly vs contributed (contributions are positive amounts against fund category)
      final Map<int, double> contribByFundId = {};
      for (final f in sinkingFunds) {
        if (f.id == null || f.budgetCategoryId == null) continue;
        double contributed = 0;
        for (final t in transactions) {
          if (t.categoryId == f.budgetCategoryId &&
              !t.date.isBefore(periodStart) &&
              t.date.isBefore(endExclusive) &&
              t.amount > 0) {
            contributed += t.amount;
          }
        }
        contribByFundId[f.id!] = contributed;
      }
      final nextStart = closeAt;

      String action = 'closeOnly';
      int? transferCategoryId;
      String? transferNote;

      if (mode == PeriodCloseAction.carryIncome) {
        action = 'carryIncome';
      } else if (mode == PeriodCloseAction.carryByCategory) {
        action = 'carryByCategory';
      } else if (mode == PeriodCloseAction.payDebt) {
        final liab = selectedLiab;
        if (liab == null) {
          if (ctx.mounted) {
            ScaffoldMessenger.of(ctx).showSnackBar(
              const SnackBar(content: Text('Please add/select a liability.')),
            );
          }
          return;
        }
        action = 'payDebt';
        transferCategoryId = liab.budgetCategoryId;
        transferNote = 'Period close payment ($periodLabel) - ${liab.name}';
      } else if (mode == PeriodCloseAction.contributeFund) {
        final fund = selectedFund;
        if (fund == null || fund.budgetCategoryId == null) {
          if (ctx.mounted) {
            ScaffoldMessenger.of(ctx).showSnackBar(
              const SnackBar(
                content: Text(
                  'Please add/select a valid sinking fund with a category.',
                ),
              ),
            );
          }
          return;
        }
        action = 'contributeFund';
        transferCategoryId = fund.budgetCategoryId!;
        transferNote =
            'Period close contribution ($periodLabel) - ${fund.name}';
      }

      final rawCarryIncome = await db.getSetting(
        AppFormatters.carryIncomeKey(periodStart),
      );
      final activeCarryIncome = double.tryParse(rawCarryIncome ?? '') ?? 0.0;

      await db.closePeriodAtomic(
        periodStart: periodStart,
        closeAt: closeAt,
        nextStart: nextStart,
        action: action,
        totalLeftover: totalLeftover,
        transferCategoryId: transferCategoryId,
        transferNote: transferNote,
        carryIncome: activeCarryIncome,
        categories: categories,
        incomeSources: incomeSources,
        liabilities: liabilities,
        sinkingFunds: sinkingFunds,
        spentByCategory: spentAllCats,
        paidByLiabilityId: paidByLiabilityId,
        contributedByFundId: contribByFundId,
      );

      if (ctx.mounted) {
        try {
          await Provider.of<AppState>(ctx, listen: false).refresh();
        } catch (_) {}
      }

      if (ctx.mounted) {
        final successMsg =
            (totalLeftover > 0.01 && mode != PeriodCloseAction.none)
            ? 'Period closed! $formattedLeftover put to work.'
            : 'Closed $periodLabel';
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text(successMsg)));
      }
    } catch (e, st) {
      debugPrint('Failed to close period: $e\n$st');
      final ctx =
          NavigationService.instance.navigatorKey.currentContext ?? context;
      final userMessage = mutationFailureMessage(
        e,
        fallback: 'Failed to close period. Please try again.',
      );
      if (ctx.mounted) {
        ScaffoldMessenger.of(
          ctx,
        ).showSnackBar(SnackBar(content: Text(userMessage)));
      }
    }
  }
}
