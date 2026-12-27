import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rminder_app/db/rminder_database.dart';
import 'package:rminder_app/models/models.dart' as models;
import 'package:rminder_app/providers/app_state.dart';
import 'package:rminder_app/screens/budget_screen.dart';
import 'package:rminder_app/screens/liability_screen.dart';
import 'package:rminder_app/screens/reports_screen.dart';
import 'package:rminder_app/screens/savings_screen.dart';
import 'package:rminder_app/screens/transaction_screen.dart';
import 'package:rminder_app/screens/user_guide.dart';
import 'package:rminder_app/services/period_summary_service.dart';
import 'package:rminder_app/theme/app_theme.dart';
import 'package:rminder_app/widgets/compact_cards.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _resetDatabase() async {
  await RMinderDatabase.instance.close();
  final db = await RMinderDatabase.instance.database;
  const tables = <String>[
    'category_carryovers',
    'fund_snapshots',
    'liability_snapshots',
    'spending_snapshots',
    'income_snapshots',
    'budget_snapshots',
    'extra_payments',
    'transactions',
    'sinking_funds',
    'liabilities',
    'income_sources',
    'closed_months',
    'settings',
    'categories',
  ];
  for (final table in tables) {
    await db.delete(table);
  }
  await RMinderDatabase.instance.close();
}

Future<AppState> _createLoadedAppState(
  WidgetTester tester, {
  Future<void> Function(RMinderDatabase db)? seed,
}) async {
  late AppState state;
  await tester.runAsync(() async {
    final db = RMinderDatabase.instance;
    final now = DateTime.now();
    await db.setActivePeriodStart(DateTime(now.year, now.month, 1));
    await db.setSetting('user_guide_shown', '1');
    if (seed != null) {
      await seed(db);
    }
    state = AppState();
    await state.loadAllData();
  });
  addTearDown(state.dispose);
  return state;
}

Widget _wrapWithApp(AppState state, Widget home, {ThemeData? theme}) {
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(
      theme: theme ?? AppTheme.light(),
      home: home,
    ),
  );
}

void _useMobileViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await _resetDatabase();
  });

  tearDown(() async {
    await RMinderDatabase.instance.close();
  });

  group('Onboarding & first-time zero-income persona', () {
    testWidgets(
      'shows 3-step Get Started checklist, Add Income CTA, and actionable SnackBar for zero-income user',
      (WidgetTester tester) async {
        _useMobileViewport(tester);
        final appState = await _createLoadedAppState(tester);

        await tester.pumpWidget(_wrapWithApp(appState, const BudgetPage()));
        await tester.pumpAndSettle();

        expect(find.text('Ready to Assign'), findsOneWidget);
        expect(find.text('Add Income →'), findsOneWidget);
        expect(find.text('GET STARTED'), findsOneWidget);
        expect(find.text('0 of 3 done'), findsOneWidget);
        expect(find.text('1. Add your income'), findsOneWidget);
        expect(find.text('2. Set expense limits'), findsOneWidget);
        expect(find.text('3. Log your first spend'), findsOneWidget);
        expect(find.text('No expense categories yet'), findsOneWidget);

        // No alarming stacked banners for a brand-new user.
        expect(find.byType(CollapsibleAttentionPill), findsNothing);

        // Tapping Add Category with zero income shows an actionable SnackBar instead of a dead end.
        final addCatBtn = find.text('Add Category');
        await tester.ensureVisible(addCatBtn);
        await tester.tap(addCatBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(
          find.text('Add your income first to start assigning.'),
          findsOneWidget,
        );
        expect(find.text('Add Income'), findsOneWidget);
      },
    );

    testWidgets(
      'displays calm Every RM assigned badge and collapsed Income bar once balanced',
      (WidgetTester tester) async {
        _useMobileViewport(tester);
        final appState = await _createLoadedAppState(
          tester,
          seed: (db) async {
            await db.insertIncomeSource(
              const models.IncomeSource(name: 'Salary', amount: 3000),
            );
            await db.insertCategory(
              const models.BudgetCategory(
                name: 'Food',
                budgetLimit: 3000,
                spent: 0,
                inBudget: true,
              ),
            );
          },
        );

        await tester.pumpWidget(_wrapWithApp(appState, const BudgetPage()));
        await tester.pumpAndSettle();

        expect(find.text('Every RM assigned ✓'), findsOneWidget);
        expect(find.text('Income · RM 3,000.00'), findsOneWidget);
        expect(find.text('GET STARTED'), findsNothing);
        expect(find.byType(CollapsibleAttentionPill), findsNothing);
      },
    );
  });

  group('3-slide User Guide & Skip autonomy', () {
    testWidgets(
      'steps through all 3 slides with Next/Back and dismisses via Get Started',
      (WidgetTester tester) async {
        _useMobileViewport(tester);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: FilledButton(
                    onPressed: () => showUserGuide(ctx),
                    child: const Text('Open Guide'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Guide'));
        await tester.pumpAndSettle();

        // Slide 1
        expect(find.text('1 / 3'), findsOneWidget);
        expect(find.text('Skip'), findsOneWidget);
        expect(find.text('Income & Assign'), findsOneWidget);
        expect(find.text('Give every Ringgit a clear job.'), findsOneWidget);
        expect(find.text('Back'), findsNothing);
        expect(find.text('Next'), findsOneWidget);

        // Slide 2
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('2 / 3'), findsOneWidget);
        expect(find.text('Track Effortlessly'), findsOneWidget);
        expect(find.text('Back'), findsOneWidget);
        expect(find.text('Next'), findsOneWidget);

        // Back to Slide 1
        await tester.tap(find.text('Back'));
        await tester.pumpAndSettle();
        expect(find.text('1 / 3'), findsOneWidget);
        expect(find.text('Income & Assign'), findsOneWidget);

        // Advance to Slide 3
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('3 / 3'), findsOneWidget);
        expect(find.text('Grow Every Period'), findsOneWidget);
        expect(find.text('Get Started'), findsOneWidget);

        // Dismiss on Get Started
        await tester.tap(find.text('Get Started'));
        await tester.pumpAndSettle();
        expect(find.text('Grow Every Period'), findsNothing);
      },
    );

    testWidgets('top-right Skip dismisses User Guide immediately', (
      WidgetTester tester,
    ) async {
      _useMobileViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: FilledButton(
                  onPressed: () => showUserGuide(ctx),
                  child: const Text('Open Guide'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Guide'));
      await tester.pumpAndSettle();

      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(find.text('Income & Assign'), findsNothing);
      expect(find.text('1 / 3'), findsNothing);
    });
  });

  group('Celebratory Debt-Free state & Snowball Focus', () {
    testWidgets(
      'renders celebratory Debt-free! empty state when user has no active liabilities',
      (WidgetTester tester) async {
        _useMobileViewport(tester);
        final appState = await _createLoadedAppState(tester);

        await tester.pumpWidget(
          _wrapWithApp(appState, const LiabilitiesPage()),
        );
        await tester.pumpAndSettle();

        expect(find.text('Debt-free! 🎉'), findsOneWidget);
        expect(
          find.text(
            'No active liabilities. Add a loan or credit card anytime to track payoff.',
          ),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.celebration_outlined), findsOneWidget);
        expect(find.text('Add liability'), findsOneWidget);
      },
    );

    testWidgets(
      'highlights smallest active liability with Focus badge and communicates status via text',
      (WidgetTester tester) async {
        _useMobileViewport(tester);
        final appState = await _createLoadedAppState(
          tester,
          seed: (db) async {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final ptptnCatId = await db.ensureDebtCategory(
              'PTPTN',
              planned: 200,
            );
            await db.insertLiability(
              models.Liability(
                name: 'PTPTN',
                balance: 1500,
                planned: 200,
                budgetCategoryId: ptptnCatId,
              ),
            );
            await db.insertTransaction(
              models.Transaction(
                categoryId: ptptnCatId,
                amount: 200,
                date: today,
                note: 'Monthly payment',
              ),
            );

            final carCatId = await db.ensureDebtCategory(
              'Car Loan',
              planned: 600,
            );
            await db.insertLiability(
              models.Liability(
                name: 'Car Loan',
                balance: 12000,
                planned: 600,
                budgetCategoryId: carCatId,
              ),
            );
          },
        );

        await tester.pumpWidget(
          _wrapWithApp(appState, const LiabilitiesPage()),
        );
        await tester.pumpAndSettle();

        expect(find.text('Focus'), findsOneWidget);
        expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
        expect(find.text('Min met ✓'), findsOneWidget);
        expect(find.text('RM 600 due'), findsOneWidget);
      },
    );
  });

  group('CollapsibleAttentionPill calm state machine', () {
    testWidgets('balanced state collapses to zero size', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Center(child: CollapsibleAttentionPill()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pillSize = tester.getSize(find.byType(CollapsibleAttentionPill));
      expect(pillSize, Size.zero);
    });

    testWidgets('ready-to-assign state renders calm opportunity pill with action', (
      WidgetTester tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(12),
              child: CollapsibleAttentionPill(
                opportunityMessage: 'RM 250.00 ready to assign',
                opportunityActionLabel: 'Assign →',
                onOpportunityTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('RM 250.00 ready to assign'), findsOneWidget);
      expect(find.text('Assign →'), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);

      await tester.tap(find.text('Assign →'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });

    testWidgets(
      'overspent/over-allocated state renders collapsed review pill and reveals actions on tap',
      (WidgetTester tester) async {
        var adjusted = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(12),
                child: CollapsibleAttentionPill(
                  items: [
                    AttentionPillRow(
                      message: 'Plan is RM 120.00 above income',
                      actionLabel: 'Review plan',
                      onAction: () {},
                    ),
                    AttentionPillRow(
                      message: 'Dining is RM 24.00 over plan',
                      actionLabel: 'Adjust',
                      onAction: () => adjusted = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Collapsed by default: avoids stacked warning wall.
        expect(find.text('2 items to review'), findsOneWidget);
        expect(find.text('Dining is RM 24.00 over plan'), findsNothing);

        // Tap to expand and trigger 1-tap Adjust action.
        await tester.tap(find.text('2 items to review'));
        await tester.pumpAndSettle();

        expect(find.text('Plan is RM 120.00 above income'), findsOneWidget);
        expect(find.text('Dining is RM 24.00 over plan'), findsOneWidget);
        expect(find.text('Adjust'), findsOneWidget);

        await tester.tap(find.text('Adjust'));
        await tester.pumpAndSettle();
        expect(adjusted, isTrue);
      },
    );

    test(
      'PeriodSummaryService omits mid-period savings shortfall warnings while surfacing overspent expense',
      () {
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, 1);
        final summary = PeriodSummaryService.buildActiveSummary(
          periodStart: start,
          periodEndInclusive: now,
          categories: const [
            models.BudgetCategory(
              id: 1,
              name: 'Dining',
              budgetLimit: 200,
              spent: 0,
              inBudget: true,
            ),
            models.BudgetCategory(
              id: 2,
              name: 'Emergency',
              budgetLimit: 500,
              spent: 0,
              inBudget: true,
            ),
          ],
          transactions: [
            models.Transaction(
              id: 10,
              categoryId: 1,
              amount: 230,
              date: now,
              note: 'Dinner',
            ),
          ],
          liabilities: const [],
          sinkingFunds: const [
            models.SinkingFund(
              id: 1,
              name: 'Emergency',
              targetAmount: 5000,
              balance: 1000,
              monthlyContribution: 500,
              budgetCategoryId: 2,
            ),
          ],
          incomeSources: const [
            models.IncomeSource(id: 1, name: 'Salary', amount: 3000),
          ],
          paidByLiabilityId: const {},
          contributedByFundId: const {1: 0.0},
        );

        expect(summary.attentionItems.length, 1);
        expect(summary.attentionItems.first.message, 'Dining is RM 30.00 over plan');
        expect(summary.attentionItems.first.actionLabel, 'Adjust');
        expect(
          summary.attentionItems.any(
            (item) => item.message.toLowerCase().contains('shortfall'),
          ),
          isFalse,
        );
      },
    );
  });

  group('Goal-focused saver positive micro-feedback', () {
    testWidgets(
      'shows milestone badge, calm pace cue, tooltips, and Top up plan chip in Contribute sheet',
      (WidgetTester tester) async {
        _useMobileViewport(tester);
        final appState = await _createLoadedAppState(
          tester,
          seed: (db) async {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final fundCatId = await db.ensureSavingsCategory(
              'Emergency Fund',
              monthly: 300,
            );
            await db.insertSinkingFund(
              models.SinkingFund(
                name: 'Emergency Fund',
                targetAmount: 2000,
                balance: 1000,
                monthlyContribution: 300,
                budgetCategoryId: fundCatId,
              ),
            );
            await db.insertTransaction(
              models.Transaction(
                categoryId: fundCatId,
                amount: 100,
                date: today,
                note: 'Partial transfer',
              ),
            );
          },
        );

        await tester.pumpWidget(_wrapWithApp(appState, const SavingsScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Emergency Fund'), findsOneWidget);
        expect(find.text('Halfway'), findsOneWidget);
        expect(find.text('RM 200 left'), findsOneWidget);

        // Open Fund Action Sheet and verify icon tooltips.
        await tester.tap(find.text('Emergency Fund'));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Edit fund'), findsOneWidget);
        expect(find.byTooltip('Delete fund'), findsOneWidget);
        expect(find.text('Contribute'), findsOneWidget);

        // Open Contribute Sheet and verify 1-tap Top up plan & Finish goal chips.
        await tester.tap(find.text('Contribute'));
        await tester.pumpAndSettle();

        expect(find.text('Top up plan (RM 200.00)'), findsOneWidget);
        expect(find.text('Finish goal (RM 900.00)'), findsOneWidget);
      },
    );
  });

  group('Accessibility tooltips, semantics & non-color-only indicators', () {
    testWidgets(
      'Budget, Transactions, and Report expose tooltips, semantics, and text-backed statuses',
      (WidgetTester tester) async {
        _useMobileViewport(tester);
        final semantics = tester.ensureSemantics();
        try {
          final appState = await _createLoadedAppState(
            tester,
            seed: (db) async {
              final now = DateTime.now();
              final today = DateTime(now.year, now.month, now.day);
              await db.insertIncomeSource(
                const models.IncomeSource(name: 'Salary', amount: 3000),
              );
              final foodId = await db.insertCategory(
                const models.BudgetCategory(
                  name: 'Food',
                  budgetLimit: 300,
                  spent: 0,
                  inBudget: true,
                ),
              );
              await db.insertTransaction(
                models.Transaction(
                  categoryId: foodId,
                  amount: 340,
                  date: today,
                  note: 'Groceries',
                ),
              );
            },
          );

          // 1. BudgetPage: tooltips + calm attention pill + non-color-only overspent text.
          await tester.pumpWidget(_wrapWithApp(appState, const BudgetPage()));
          await tester.pumpAndSettle();

          expect(find.byTooltip('Copy previous period budget'), findsOneWidget);
          expect(find.byTooltip('More'), findsOneWidget);
          expect(find.text('1 item to review'), findsOneWidget);
          expect(find.text('-RM 40.00'), findsNWidgets(2));
          expect(find.text('over · 113%'), findsOneWidget);

          // 2. TransactionsPage: tooltips + calm ledger without repetitive "Expense" pill.
          await tester.pumpWidget(
            _wrapWithApp(appState, const TransactionsPage()),
          );
          await tester.pumpAndSettle();

          expect(find.byTooltip('Auto-capture (TnG / Bank)'), findsOneWidget);
          expect(find.byTooltip('Filter transactions'), findsOneWidget);
          expect(find.byTooltip('More'), findsOneWidget);
          expect(find.text('Expense'), findsNothing);
          expect(find.textContaining('Groceries'), findsOneWidget);

          // 3. ReportingPage: period switcher & menu tooltips exposed in Semantics tree.
          await tester.pumpWidget(
            _wrapWithApp(appState, const ReportingPage()),
          );
          await tester.pumpAndSettle();

          expect(find.byTooltip('Previous period'), findsOneWidget);
          expect(find.byTooltip('Next period'), findsOneWidget);
          expect(find.byTooltip('More'), findsOneWidget);

          final prevNode = tester.getSemantics(
            find.byTooltip('Previous period'),
          );
          final nextNode = tester.getSemantics(find.byTooltip('Next period'));
          expect(
            prevNode.tooltip == 'Previous period' ||
                prevNode.label.contains('Previous period'),
            isTrue,
          );
          expect(
            nextNode.tooltip == 'Next period' ||
                nextNode.label.contains('Next period'),
            isTrue,
          );
        } finally {
          semantics.dispose();
        }
      },
    );
  });
}
