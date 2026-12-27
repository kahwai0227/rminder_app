import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rminder_app/db/rminder_database.dart';
import 'package:rminder_app/main.dart' show MainScreen;
import 'package:rminder_app/models/models.dart' as models;
import 'package:rminder_app/providers/app_state.dart';
import 'package:rminder_app/screens/budget_screen.dart';
import 'package:rminder_app/screens/liability_screen.dart';
import 'package:rminder_app/screens/notification_capture_screen.dart';
import 'package:rminder_app/screens/reports_screen.dart';
import 'package:rminder_app/screens/savings_screen.dart';
import 'package:rminder_app/screens/transaction_screen.dart';
import 'package:rminder_app/screens/user_guide.dart';
import 'package:rminder_app/services/notification_capture_service.dart';
import 'package:rminder_app/services/period_summary_service.dart';
import 'package:rminder_app/services/transaction_notification_parser.dart';
import 'package:rminder_app/theme/app_theme.dart';
import 'package:rminder_app/utils/formatters.dart';
import 'package:rminder_app/widgets/charts.dart';
import 'package:rminder_app/widgets/compact_cards.dart';
import 'package:rminder_app/widgets/detected_transaction_sheet.dart';
import 'package:rminder_app/widgets/sheets/budget_sheets.dart';
import 'package:rminder_app/widgets/sheets/liability_sheets.dart';
import 'package:rminder_app/widgets/sheets/report_edit_sheets.dart';
import 'package:rminder_app/widgets/sheets/savings_sheets.dart';
import 'package:rminder_app/widgets/sheets/transaction_filter_sheet.dart';
import 'package:rminder_app/widgets/sheets/transaction_form_sheet.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = l1 > l2 ? l1 : l2;
  final darker = l1 > l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

Future<void> _resetAndSeedDenseDatabase() async {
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

  final dbApi = RMinderDatabase.instance;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day, 10, 30);
  final activeStart = DateTime(now.year, now.month, 1);
  final prevStart = DateTime(now.year, now.month - 1, 1);
  final prevCloseAt = DateTime(now.year, now.month, 1).subtract(
    const Duration(hours: 2),
  );

  // Prevent first-run user guide modal from auto-opening over MainScreen.
  await dbApi.setSetting('user_guide_shown', '1');
  await dbApi.setActivePeriodStart(activeStart);
  await dbApi.setSetting(AppFormatters.carryIncomeKey(activeStart), '350.00');

  // Income sources
  await dbApi.insertIncomeSource(
    const models.IncomeSource(name: 'Monthly Salary', amount: 6500.00),
  );
  await dbApi.insertIncomeSource(
    const models.IncomeSource(name: 'Freelance', amount: 1200.00),
  );

  // Expense categories (6 active in-budget + 1 inactive for reactivation dropdown)
  final groceriesId = await dbApi.insertCategory(
    const models.BudgetCategory(
      name: 'Groceries & Food',
      budgetLimit: 1200.00,
      spent: 0,
      inBudget: true,
    ),
  );
  final transportId = await dbApi.insertCategory(
    const models.BudgetCategory(
      name: 'Transport & Tolls',
      budgetLimit: 450.00,
      spent: 0,
      inBudget: true,
    ),
  );
  final utilitiesId = await dbApi.insertCategory(
    const models.BudgetCategory(
      name: 'Utilities & Wifi',
      budgetLimit: 380.00,
      spent: 0,
      inBudget: true,
    ),
  );
  final diningId = await dbApi.insertCategory(
    const models.BudgetCategory(
      name: 'Dining Out',
      budgetLimit: 600.00,
      spent: 0,
      inBudget: true,
    ),
  );
  final healthId = await dbApi.insertCategory(
    const models.BudgetCategory(
      name: 'Health & Gym',
      budgetLimit: 300.00,
      spent: 0,
      inBudget: true,
    ),
  );
  final familyId = await dbApi.insertCategory(
    const models.BudgetCategory(
      name: 'Family Care',
      budgetLimit: 500.00,
      spent: 0,
      inBudget: true,
    ),
  );
  await dbApi.insertCategory(
    const models.BudgetCategory(
      name: 'Subscriptions',
      budgetLimit: 120.00,
      spent: 0,
      inBudget: false,
    ),
  );

  // Sinking funds (halfway milestone, near goal, reached)
  final emergencyCatId = await dbApi.ensureSavingsCategory(
    'Emergency Fund',
    monthly: 800.00,
  );
  final emergencyFundId = await dbApi.insertSinkingFund(
    models.SinkingFund(
      name: 'Emergency Fund',
      targetAmount: 10000.00,
      balance: 5500.00,
      monthlyContribution: 800.00,
      budgetCategoryId: emergencyCatId,
    ),
  );

  final japanCatId = await dbApi.ensureSavingsCategory(
    'Japan Holiday',
    monthly: 500.00,
  );
  final japanFundId = await dbApi.insertSinkingFund(
    models.SinkingFund(
      name: 'Japan Holiday',
      targetAmount: 5000.00,
      balance: 4200.00,
      monthlyContribution: 500.00,
      budgetCategoryId: japanCatId,
    ),
  );

  final laptopCatId = await dbApi.ensureSavingsCategory(
    'New Laptop',
    monthly: 300.00,
  );
  await dbApi.insertSinkingFund(
    models.SinkingFund(
      name: 'New Laptop',
      targetAmount: 3000.00,
      balance: 3000.00,
      monthlyContribution: 300.00,
      budgetCategoryId: laptopCatId,
    ),
  );

  // Liabilities (2 active + 1 archived paid-off)
  final cardCatId = await dbApi.ensureDebtCategory(
    'Credit Card',
    planned: 350.00,
  );
  final cardLiabId = await dbApi.insertLiability(
    models.Liability(
      name: 'Credit Card',
      balance: 1850.00,
      planned: 350.00,
      budgetCategoryId: cardCatId,
    ),
  );

  final carCatId = await dbApi.ensureDebtCategory('Car Loan', planned: 750.00);
  final carLiabId = await dbApi.insertLiability(
    models.Liability(
      name: 'Car Loan',
      balance: 24500.00,
      planned: 750.00,
      budgetCategoryId: carCatId,
    ),
  );

  final ptptnCatId = await dbApi.ensureDebtCategory(
    'PTPTN Cleared',
    planned: 200.00,
  );
  await dbApi.insertLiability(
    models.Liability(
      name: 'PTPTN Cleared',
      balance: 0.00,
      planned: 200.00,
      budgetCategoryId: ptptnCatId,
      isArchived: true,
    ),
  );

  // Active-period transactions across multiple days (over-budget, near-limit,
  // debt payment, savings contribution, and savings withdrawal)
  DateTime safeDate(int daysBack) {
    final candidate = today.subtract(Duration(days: daysBack));
    if (candidate.isBefore(activeStart)) return activeStart;
    return candidate;
  }

  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: groceriesId,
      amount: 780.50,
      date: safeDate(0),
      note: 'Jaya Grocer weekly haul',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: groceriesId,
      amount: 540.00,
      date: safeDate(1),
      note: 'Village Grocer pantry',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: transportId,
      amount: 410.00,
      date: safeDate(1),
      note: 'Petronas fuel & TnG RFID',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: utilitiesId,
      amount: 215.40,
      date: safeDate(2),
      note: 'TNB & Unifi Fibre',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: diningId,
      amount: 145.90,
      date: safeDate(2),
      note: 'ZUS Coffee & lunch',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: healthId,
      amount: 180.00,
      date: safeDate(3),
      note: 'Gym membership',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: familyId,
      amount: 250.00,
      date: safeDate(3),
      note: 'Parents allowance',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: cardCatId,
      amount: 400.00,
      date: safeDate(1),
      note: 'Card payment + extra',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: emergencyCatId,
      amount: 800.00,
      date: safeDate(0),
      note: 'Monthly emergency transfer',
    ),
  );
  await dbApi.insertTransaction(
    models.Transaction(
      categoryId: japanCatId,
      amount: -150.00,
      date: safeDate(0),
      note: 'JR Pass deposit withdrawal',
    ),
  );

  // Seed a closed previous period so Report PeriodSwitcherBar, Spend delta pill,
  // and Trends PeriodComparisonLineChart all render real historical data.
  final allCats = await dbApi.getCategories();
  final allIncomes = await dbApi.getIncomeSources();
  final allLiabs = await dbApi.getAllLiabilities();
  final allFunds = await dbApi.getSinkingFunds();

  await dbApi.closePeriodAtomic(
    periodStart: prevStart,
    closeAt: prevCloseAt,
    nextStart: activeStart,
    action: 'carryIncome',
    totalLeftover: 350.00,
    categories: allCats,
    incomeSources: allIncomes,
    liabilities: allLiabs,
    sinkingFunds: allFunds,
    spentByCategory: {
      groceriesId: 1100.00,
      transportId: 390.00,
      utilitiesId: 220.00,
      diningId: 480.00,
    },
    paidByLiabilityId: {cardLiabId: 350.00, carLiabId: 750.00},
    contributedByFundId: {emergencyFundId: 800.00, japanFundId: 500.00},
  );
}

Future<List<FlutterErrorDetails>> _collectErrors(
  WidgetTester tester,
  Future<void> Function() action,
) async {
  final errors = <FlutterErrorDetails>[];
  final prev = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    errors.add(details);
  };
  try {
    await action();
    final dynamic exc = tester.takeException();
    if (exc != null) {
      errors.add(FlutterErrorDetails(exception: exc));
    }
  } finally {
    FlutterError.onError = prev;
  }
  return errors;
}

void _expectNoLayoutErrors(
  List<FlutterErrorDetails> errors,
  String scenario,
) {
  expect(
    errors,
    isEmpty,
    reason:
        'Expected zero Flutter layout/overflow errors for [$scenario], '
        'but captured ${errors.length}:\n'
        '${errors.map((e) => e.exceptionAsString()).join('\n---\n')}',
  );
}

void _configureViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
}

Widget _wrapWithApp({
  required AppState appState,
  required Widget child,
  ThemeData? theme,
  double textScale = 1.0,
  Key? appKey,
}) {
  return ChangeNotifierProvider<AppState>.value(
    value: appState,
    child: MaterialApp(
      key: appKey,
      debugShowCheckedModeBanner: false,
      theme: theme ?? AppTheme.light(),
      builder: (context, widget) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: widget ?? const SizedBox.shrink(),
        );
      },
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppState appState;

  setUpAll(() async {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    NotificationCaptureService.instance.pendingTransactions.value = const [];
    NotificationCaptureService.instance.openRequestedTransaction.value = null;
    await _resetAndSeedDenseDatabase();
    appState = AppState();
    await appState.loadAllData();
  });

  tearDown(() async {
    NotificationCaptureService.instance.pendingTransactions.value = const [];
    NotificationCaptureService.instance.openRequestedTransaction.value = null;
    appState.dispose();
    await RMinderDatabase.instance.close();
  });

  // ===========================================================================
  // 1. Theme Presets (3 Presets x Light & Dark) Integrity & Contrast Audit
  // ===========================================================================
  group('3 Theme Presets x Light & Dark Modes', () {
    test('all 3 presets round-trip storage keys and build crisp flat themes', () {
      for (final preset in AppThemePreset.values) {
        final stored = AppTheme.presetToStorage(preset);
        expect(AppTheme.presetFromStorage(stored), preset);
        expect(AppTheme.presetLabel(preset), isNotEmpty);

        for (final isDark in [false, true]) {
          final theme = isDark
              ? AppTheme.dark(preset: preset)
              : AppTheme.light(preset: preset);
          final scheme = theme.colorScheme;
          final fin = theme.extension<FinanceColors>();

          expect(fin, isNotNull, reason: '$preset dark=$isDark missing FinanceColors');
          expect(theme.cardTheme.elevation, 0);
          expect(theme.appBarTheme.elevation, 0);
          expect(theme.appBarTheme.toolbarHeight, 48);
          expect(
            theme.scaffoldBackgroundColor,
            isNot(equals(scheme.surfaceContainerLow)),
            reason: '$preset dark=$isDark canvas should separate from card surface',
          );

          // Core text legibility (WCAG AA >= 4.5:1 for primary & muted copy)
          expect(
            _contrastRatio(scheme.onSurface, scheme.surfaceContainerLow),
            greaterThanOrEqualTo(4.5),
            reason: '$preset dark=$isDark onSurface contrast',
          );
          expect(
            _contrastRatio(scheme.onSurfaceVariant, scheme.surfaceContainerLow),
            greaterThanOrEqualTo(4.5),
            reason: '$preset dark=$isDark onSurfaceVariant contrast',
          );
          // Accent & pill minimum legibility (>= 3.0:1 UI/large text baseline)
          expect(
            _contrastRatio(scheme.onPrimary, scheme.primary),
            greaterThanOrEqualTo(3.0),
            reason: '$preset dark=$isDark onPrimary/primary contrast',
          );
          expect(
            _contrastRatio(fin!.positive, fin.positiveContainer),
            greaterThanOrEqualTo(3.0),
            reason: '$preset dark=$isDark positive pill contrast',
          );
          expect(
            _contrastRatio(fin.negative, fin.negativeContainer),
            greaterThanOrEqualTo(3.0),
            reason: '$preset dark=$isDark negative pill contrast',
          );
          expect(
            _contrastRatio(fin.warning, fin.warningContainer),
            greaterThanOrEqualTo(3.0),
            reason: '$preset dark=$isDark warning pill contrast',
          );
          expect(
            _contrastRatio(fin.savings, fin.savingsContainer),
            greaterThanOrEqualTo(3.0),
            reason: '$preset dark=$isDark savings pill contrast',
          );
          expect(
            _contrastRatio(fin.debt, fin.debtContainer),
            greaterThanOrEqualTo(3.0),
            reason: '$preset dark=$isDark debt pill contrast',
          );
        }
      }
    });

    testWidgets(
      'all 6 primary screens render cleanly across all 3 theme presets in Light & Dark at 360x780',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        _configureViewport(tester, const Size(360, 780));

        final screenFactories = <String, Widget Function()>{
          'BudgetPage': () => const BudgetPage(),
          'TransactionsPage': () => const TransactionsPage(),
          'SavingsScreen': () => const SavingsScreen(),
          'LiabilitiesPage': () => const LiabilitiesPage(),
          'ReportingPage': () => const ReportingPage(),
          'NotificationCaptureScreen': () => const NotificationCaptureScreen(),
        };

        for (final preset in AppThemePreset.values) {
          for (final isDark in [false, true]) {
            final theme = isDark
                ? AppTheme.dark(preset: preset)
                : AppTheme.light(preset: preset);
            final modeLabel = isDark ? 'dark' : 'light';

            for (final entry in screenFactories.entries) {
              final errors = await _collectErrors(tester, () async {
                await tester.pumpWidget(
                  _wrapWithApp(
                    appKey: ValueKey('${entry.key}-$preset-$modeLabel'),
                    appState: appState,
                    theme: theme,
                    child: entry.value(),
                  ),
                );
                await tester.pumpAndSettle();
              });
              _expectNoLayoutErrors(
                errors,
                '${entry.key} / $preset / $modeLabel / 360x780',
              );
            }
          }
        }
      },
    );
  });

  // ===========================================================================
  // 2. Small-Phone Ergonomics (360x780, 320x640, 390x844) & 1.3x Text Scale
  // ===========================================================================
  group('Redesigned Screens at Small Phone Widths & 1.3x Text Scale', () {
    const viewports = <({String label, Size size, double scale})>[
      (label: '390x844 @1.0x', size: Size(390, 844), scale: 1.0),
      (label: '360x780 @1.0x', size: Size(360, 780), scale: 1.0),
      (label: '320x640 @1.0x', size: Size(320, 640), scale: 1.0),
      (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
      (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
    ];

    testWidgets('BudgetPage renders dense data & expanded sections without overflow', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final vp in viewports) {
        _configureViewport(tester, vp.size);
        final errors = await _collectErrors(tester, () async {
          await tester.pumpWidget(
            _wrapWithApp(
              appKey: ValueKey('budget-${vp.label}'),
              appState: appState,
              textScale: vp.scale,
              child: const BudgetPage(),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(CompactKpiStrip), findsOneWidget);
          expect(find.byType(GroupedSurface), findsWidgets);
          expect(find.text('Log'), findsOneWidget);

          // Expand KPI strip breakdown, attention pill, and collapsed Income bar
          await tester.tap(find.byType(CompactKpiStrip));
          await tester.pumpAndSettle();

          final reviewPill = find.byType(CollapsibleAttentionPill);
          if (reviewPill.evaluate().isNotEmpty) {
            await tester.ensureVisible(reviewPill.first);
            await tester.tap(reviewPill.first);
            await tester.pumpAndSettle();
          }

          final incomeBar = find.textContaining('Income ·').first;
          await tester.ensureVisible(incomeBar);
          await tester.tap(incomeBar);
          await tester.pumpAndSettle();
        });
        _expectNoLayoutErrors(errors, 'BudgetPage ${vp.label}');
      }
    });

    testWidgets(
      'TransactionsPage renders multi-day ledger, pending capture pill & summary bar without overflow',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        NotificationCaptureService.instance.pendingTransactions.value = [
          DetectedTransaction(
            id: 'tx_pending_1',
            packageName: 'my.com.tngdigital.ewallet',
            sourceName: "Touch 'n Go eWallet",
            amount: 14.90,
            merchant: 'ZUS COFFEE KLCC',
            timestamp: DateTime.now(),
            rawTitle: 'Payment Successful',
            rawText: 'You have paid RM 14.90 to ZUS COFFEE KLCC via DuitNow QR.',
          ),
        ];

        for (final vp in viewports) {
          _configureViewport(tester, vp.size);
          final errors = await _collectErrors(tester, () async {
            await tester.pumpWidget(
              _wrapWithApp(
                appKey: ValueKey('txns-${vp.label}'),
                appState: appState,
                textScale: vp.scale,
                child: const TransactionsPage(),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Activity'), findsOneWidget);
            expect(find.byType(CompactListRow), findsWidgets);
            expect(find.text('Log'), findsOneWidget);
          });
          _expectNoLayoutErrors(errors, 'TransactionsPage ${vp.label}');
        }
      },
    );

    testWidgets('SavingsScreen renders milestones, pace pills & KPI strip without overflow', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final vp in viewports) {
        _configureViewport(tester, vp.size);
        final errors = await _collectErrors(tester, () async {
          await tester.pumpWidget(
            _wrapWithApp(
              appKey: ValueKey('savings-${vp.label}'),
              appState: appState,
              textScale: vp.scale,
              child: const SavingsScreen(),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(CompactKpiStrip), findsOneWidget);
          expect(find.text('Savings Funds'), findsOneWidget);
          expect(find.text('Emergency Fund'), findsOneWidget);
          expect(find.text('Japan Holiday'), findsOneWidget);
          expect(find.text('New Laptop'), findsOneWidget);
        });
        _expectNoLayoutErrors(errors, 'SavingsScreen ${vp.label}');
      }
    });

    testWidgets(
      'LiabilitiesPage renders Snowball Focus, expanded KPI & paid-off archive without overflow',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final vp in viewports) {
          _configureViewport(tester, vp.size);
          final errors = await _collectErrors(tester, () async {
            await tester.pumpWidget(
              _wrapWithApp(
                appKey: ValueKey('liab-${vp.label}'),
                appState: appState,
                textScale: vp.scale,
                child: const LiabilitiesPage(),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.byType(CompactKpiStrip), findsOneWidget);
            expect(find.text('Liability Accounts'), findsOneWidget);
            expect(find.text('Credit Card'), findsOneWidget);
            expect(find.text('Car Loan'), findsOneWidget);

            // Expand KPI details and Paid-off archive
            await tester.tap(find.byType(CompactKpiStrip));
            await tester.pumpAndSettle();
            final archiveRow = find.textContaining('Paid-off archive');
            await tester.ensureVisible(archiveRow);
            await tester.tap(archiveRow);
            await tester.pumpAndSettle();
            expect(find.text('PTPTN Cleared'), findsOneWidget);
          });
          _expectNoLayoutErrors(errors, 'LiabilitiesPage ${vp.label}');
        }
      },
    );

    testWidgets(
      'ReportingPage renders PeriodSwitcherBar, KPI strip & all 4 segments without overflow',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final vp in viewports) {
          _configureViewport(tester, vp.size);
          final errors = await _collectErrors(tester, () async {
            await tester.pumpWidget(
              _wrapWithApp(
                appKey: ValueKey('report-${vp.label}'),
                appState: appState,
                textScale: vp.scale,
                child: const ReportingPage(),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.byType(PeriodSwitcherBar), findsOneWidget);
            expect(find.byType(CompactKpiStrip), findsOneWidget);
            expect(find.byType(BudgetAllocationChart), findsOneWidget);

            // Switch through Savings, Debt, and Trends segments
            await tester.tap(find.text('Savings'));
            await tester.pumpAndSettle();
            expect(find.text('Savings Contributions'), findsOneWidget);

            await tester.tap(find.text('Debt'));
            await tester.pumpAndSettle();
            expect(find.text('Debt Payments'), findsOneWidget);

            await tester.tap(find.text('Trends'));
            await tester.pumpAndSettle();
            expect(find.byType(PeriodComparisonLineChart), findsOneWidget);
          });
          _expectNoLayoutErrors(errors, 'ReportingPage ${vp.label}');
        }
      },
    );

    testWidgets(
      'NotificationCaptureScreen renders status header, pending queue & expanded sections without overflow',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        NotificationCaptureService.instance.pendingTransactions.value = [
          DetectedTransaction(
            id: 'cap_1',
            packageName: 'com.maybank2u.life',
            sourceName: 'Maybank MAE',
            amount: 45.50,
            merchant: 'JAYA GROCER BANGSAR',
            timestamp: DateTime.now(),
            rawTitle: 'MAE Spend Alert',
            rawText: 'RM45.50 was spent at JAYA GROCER BANGSAR.',
          ),
        ];

        for (final vp in viewports) {
          _configureViewport(tester, vp.size);
          final errors = await _collectErrors(tester, () async {
            await tester.pumpWidget(
              _wrapWithApp(
                appKey: ValueKey('capture-${vp.label}'),
                appState: appState,
                textScale: vp.scale,
                child: const NotificationCaptureScreen(),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('Notification Listener'), findsOneWidget);

            // Pending section may sit below the fold on 320x640 @ 1.3x.
            final pendingHeader = find.text('Pending Detected');
            await tester.scrollUntilVisible(pendingHeader, 200);
            expect(pendingHeader, findsOneWidget);
            final pendingMerchant = find.text('JAYA GROCER BANGSAR');
            await tester.scrollUntilVisible(pendingMerchant, 200);
            expect(pendingMerchant, findsOneWidget);

            // Scroll & expand Supported Apps section
            final supportedHeader = find.textContaining('Supported Apps');
            await tester.scrollUntilVisible(supportedHeader, 200);
            await tester.ensureVisible(supportedHeader);
            await tester.pumpAndSettle();
            await tester.tap(supportedHeader);
            await tester.pumpAndSettle();
          });
          _expectNoLayoutErrors(
            errors,
            'NotificationCaptureScreen ${vp.label}',
          );
        }
      },
    );
  });

  // ===========================================================================
  // 3. MainScreen Shell & Bottom NavigationBar at 320x640 & 360x780 @ 1.3x
  // ===========================================================================
  group('MainScreen NavigationBar Ergonomics', () {
    testWidgets(
      'MainScreen bottom NavigationBar renders all 5 tabs cleanly at 360x780 and 320x640 @ 1.3x',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final vp in const [
          (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
          (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
        ]) {
          _configureViewport(tester, vp.size);
          final errors = await _collectErrors(tester, () async {
            await tester.pumpWidget(
              _wrapWithApp(
                appKey: ValueKey('main-${vp.label}'),
                appState: appState,
                textScale: vp.scale,
                child: const MainScreen(),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.byType(NavigationBar), findsOneWidget);
            for (final tabLabel in const [
              'Transactions',
              'Savings',
              'Liabilities',
              'Report',
              'Budget',
            ]) {
              await tester.tap(find.text(tabLabel).last);
              await tester.pumpAndSettle();
            }
          });
          _expectNoLayoutErrors(errors, 'MainScreen ${vp.label}');
        }
        // Flush any in-flight first-run guide SQLite check & sqflite lock-warning timer.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 11));
      },
    );
  });

  // ===========================================================================
  // 4. Key Redesigned Modal Bottom Sheets & Charts at 360x780 & 320x640 @ 1.3x
  // ===========================================================================
  group('Bottom Sheets & Charts Small-Phone Overflow Checks', () {
    var harnessCounter = 0;

    Future<void> pumpSheetHarness(
      WidgetTester tester, {
      required Size size,
      required double textScale,
      required void Function(BuildContext ctx) onOpen,
      bool runAsyncDelayAfterTap = false,
      Future<void> Function(WidgetTester tester)? afterOpen,
    }) async {
      harnessCounter++;
      _configureViewport(tester, size);
      await tester.pumpWidget(
        _wrapWithApp(
          appKey: ValueKey('sheet-$harnessCounter-${size.width}x${size.height}@$textScale'),
          appState: appState,
          textScale: textScale,
          child: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: FilledButton(
                  onPressed: () => onOpen(ctx),
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Sheet'));
      if (runAsyncDelayAfterTap) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
      }
      await tester.pumpAndSettle();
      if (afterOpen != null) {
        await afterOpen(tester);
      }
    }

    testWidgets('showTransactionFormSheet at 360x780 and 320x640 @ 1.3x', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final vp in const [
        (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
        (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
      ]) {
        final errors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: vp.size,
            textScale: vp.scale,
            onOpen: (ctx) => showTransactionFormSheet(ctx),
            afterOpen: (t) async {
              expect(find.text('Log Transaction'), findsOneWidget);
              expect(find.text('Today'), findsOneWidget);
              expect(find.text('Yesterday'), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(errors, 'showTransactionFormSheet ${vp.label}');
      }
    });

    testWidgets('showTransactionFilterSheet at 360x780 and 320x640 @ 1.3x', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final vp in const [
        (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
        (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
      ]) {
        final errors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: vp.size,
            textScale: vp.scale,
            onOpen: (ctx) => showTransactionFilterSheet(
              ctx,
              initialFilter: TransactionFilterState.empty,
            ),
            afterOpen: (t) async {
              expect(find.text('Filter Transactions'), findsOneWidget);
              expect(find.text('Apply Filters'), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(errors, 'showTransactionFilterSheet ${vp.label}');
      }
    });

    testWidgets('showCategoryFormSheet at 360x780 and 320x640 @ 1.3x', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final vp in const [
        (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
        (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
      ]) {
        final errors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: vp.size,
            textScale: vp.scale,
            onOpen: (ctx) => showCategoryFormSheet(ctx),
            afterOpen: (t) async {
              expect(find.text('Add Budget Category'), findsOneWidget);
              expect(find.text('Monthly Limit'), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(errors, 'showCategoryFormSheet ${vp.label}');
      }
    });

    testWidgets('showQuickAssignSheet across all 3 tabs at 320x640 @ 1.3x', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final errors = await _collectErrors(tester, () async {
        await pumpSheetHarness(
          tester,
          size: const Size(320, 640),
          textScale: 1.3,
          onOpen: (ctx) => showQuickAssignSheet(ctx),
          afterOpen: (t) async {
            expect(find.text('Assign Ready Cash'), findsOneWidget);
            await t.tap(find.text('Savings'));
            await t.pumpAndSettle();
            await t.tap(find.text('Debt'));
            await t.pumpAndSettle();
          },
        );
      });
      _expectNoLayoutErrors(errors, 'showQuickAssignSheet 320x640 @1.3x');
    });

    testWidgets('showSettingsSheet at 360x780 and 320x640 @ 1.3x', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final vp in const [
        (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
        (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
      ]) {
        final errors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: vp.size,
            textScale: vp.scale,
            onOpen: (ctx) => showSettingsSheet(ctx),
            afterOpen: (t) async {
              expect(find.text('Appearance & Settings'), findsOneWidget);
              expect(find.byType(CompactSegmentedBar<ThemeMode>), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(errors, 'showSettingsSheet ${vp.label}');
      }
    });

    testWidgets('showUserGuide renders all 3 slides at 360x780 and 320x640 @ 1.3x', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final vp in const [
        (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
        (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
      ]) {
        final errors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: vp.size,
            textScale: vp.scale,
            onOpen: (ctx) => showUserGuide(ctx),
            afterOpen: (t) async {
              expect(find.text('Skip'), findsOneWidget);
              expect(find.text('Income & Assign'), findsOneWidget);
              await t.tap(find.text('Next'));
              await t.pumpAndSettle();
              expect(find.text('Track Effortlessly'), findsOneWidget);
              await t.tap(find.text('Next'));
              await t.pumpAndSettle();
              expect(find.text('Grow Every Period'), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(errors, 'showUserGuide ${vp.label}');
      }
    });

    testWidgets(
      'showRecordDetectedTransactionSheet at 360x780 and 320x640 @ 1.3x',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final detected = DetectedTransaction(
          id: 'det_layout_1',
          packageName: 'my.com.tngdigital.ewallet',
          sourceName: "Touch 'n Go eWallet",
          amount: 18.90,
          merchant: 'ZUS COFFEE',
          timestamp: DateTime.now(),
          rawTitle: 'Payment Successful',
          rawText: 'You have paid RM 18.90 to ZUS COFFEE via DuitNow QR.',
        );

        for (final vp in const [
          (label: '360x780 @1.3x', size: Size(360, 780), scale: 1.3),
          (label: '320x640 @1.3x', size: Size(320, 640), scale: 1.3),
        ]) {
          final errors = await _collectErrors(tester, () async {
            await pumpSheetHarness(
              tester,
              size: vp.size,
              textScale: vp.scale,
              runAsyncDelayAfterTap: true,
              onOpen: (ctx) => showRecordDetectedTransactionSheet(ctx, detected),
              afterOpen: (t) async {
                expect(find.text('Record Detected Payment'), findsOneWidget);
                expect(find.text('Save Transaction'), findsOneWidget);
              },
            );
          });
          _expectNoLayoutErrors(
            errors,
            'showRecordDetectedTransactionSheet ${vp.label}',
          );
        }
      },
    );

    testWidgets(
      'Savings & Liability action/payment sheets render cleanly at 320x640 @ 1.3x',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fund = appState.sinkingFunds.first;
        final fundSummary = appState.activePeriodSummary.savings.firstWhere(
          (s) => s.fundId == fund.id,
        );
        final liab = appState.activeLiabilities.first;
        final debtSummary = appState.activePeriodSummary.debts.firstWhere(
          (d) => d.liabilityId == liab.id,
        );

        final fundActionErrors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: const Size(320, 640),
            textScale: 1.3,
            onOpen: (ctx) => showFundActionSheet(
              ctx,
              fund: fund,
              summary: fundSummary,
            ),
            afterOpen: (t) async {
              expect(find.text(fund.name), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(
          fundActionErrors,
          'showFundActionSheet 320x640 @1.3x',
        );

        final contributeErrors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: const Size(320, 640),
            textScale: 1.3,
            onOpen: (ctx) => showContributeFundSheet(
              ctx,
              fund: fund,
              summary: fundSummary,
            ),
            afterOpen: (t) async {
              expect(find.text('Confirm Contribution'), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(
          contributeErrors,
          'showContributeFundSheet 320x640 @1.3x',
        );

        final liabActionErrors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: const Size(320, 640),
            textScale: 1.3,
            onOpen: (ctx) => showLiabilityActionSheet(
              ctx,
              liability: liab,
              summary: debtSummary,
            ),
            afterOpen: (t) async {
              expect(find.text(liab.name), findsOneWidget);
            },
          );
        });
        _expectNoLayoutErrors(
          liabActionErrors,
          'showLiabilityActionSheet 320x640 @1.3x',
        );

        final payErrors = await _collectErrors(tester, () async {
          await pumpSheetHarness(
            tester,
            size: const Size(320, 640),
            textScale: 1.3,
            onOpen: (ctx) => showPayLiabilitySheet(
              ctx,
              liability: liab,
              summary: debtSummary,
            ),
            afterOpen: (t) async {
              expect(find.textContaining('Payment'), findsWidgets);
            },
          );
        });
        _expectNoLayoutErrors(payErrors, 'showPayLiabilitySheet 320x640 @1.3x');
      },
    );

    testWidgets(
      'BudgetAllocationChart (compactHorizontal) & PeriodComparisonLineChart at 320x640 @ 1.3x',
      (WidgetTester tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        _configureViewport(tester, const Size(320, 640));

        final errors = await _collectErrors(tester, () async {
          await tester.pumpWidget(
            _wrapWithApp(
              appState: appState,
              textScale: 1.3,
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: kCompactPagePadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CompactSectionCard(
                        child: BudgetAllocationChart(
                          compactHorizontal: true,
                          unallocatedAmount: 12500.00,
                          breakdown: [
                            CategoryBreakdown(
                              name: 'Groceries & Food',
                              spent: 980.0,
                              limit: 12500.0,
                              categoryId: 1,
                            ),
                            CategoryBreakdown(
                              name: 'Transport & Tolls',
                              spent: 320.0,
                              limit: 4200.0,
                              categoryId: 2,
                            ),
                            CategoryBreakdown(
                              name: 'Utilities & Wifi',
                              spent: 210.0,
                              limit: 1850.0,
                              categoryId: 3,
                            ),
                            CategoryBreakdown(
                              name: 'Dining Out',
                              spent: 400.0,
                              limit: 1500.0,
                              categoryId: 4,
                            ),
                            CategoryBreakdown(
                              name: 'Health & Wellness',
                              spent: 180.0,
                              limit: 950.0,
                              categoryId: 5,
                            ),
                            CategoryBreakdown(
                              name: 'Entertainment',
                              spent: 100.0,
                              limit: 600.0,
                              categoryId: 6,
                            ),
                          ],
                        ),
                      ),
                      CompactSectionCard(
                        child: PeriodComparisonLineChart(
                          points: [
                            PeriodTrendPoint(
                              periodStart: DateTime(2026, 1, 1),
                              spending: 2800.0,
                              debtPaid: 1100.0,
                              savingsContributed: 1300.0,
                            ),
                            PeriodTrendPoint(
                              periodStart: DateTime(2026, 2, 1),
                              spending: 2450.0,
                              debtPaid: 1250.0,
                              savingsContributed: 1500.0,
                            ),
                            PeriodTrendPoint(
                              periodStart: DateTime(2026, 3, 1),
                              spending: 2600.0,
                              debtPaid: 1150.0,
                              savingsContributed: 1400.0,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(BudgetAllocationChart), findsOneWidget);
          expect(find.byType(PeriodComparisonLineChart), findsOneWidget);
          expect(find.textContaining('Show all'), findsOneWidget);
        });
        _expectNoLayoutErrors(errors, 'Charts stress 320x640 @1.3x');
      },
    );

    testWidgets('StatusPill & CompactListRow with long title + badge at 320x640 @ 1.3x', (
      WidgetTester tester,
    ) async {
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      _configureViewport(tester, const Size(320, 640));

      final errors = await _collectErrors(tester, () async {
        await tester.pumpWidget(
          _wrapWithApp(
            appState: appState,
            textScale: 1.3,
            child: const Scaffold(
              body: SingleChildScrollView(
                padding: kCompactPagePadding,
                child: GroupedSurface(
                  children: [
                    CompactListRow(
                      icon: Icons.savings_outlined,
                      title: 'Emergency Rainy Day Fund',
                      titleBadge: StatusPill(
                        label: 'Almost there!',
                        color: Color(0xFF0F8A5F),
                        backgroundColor: Color(0xFFE6F6EF),
                      ),
                      subtitle: 'RM 8,500 / RM 10,000 · 3 mo',
                      trailingPrimary: 'RM 12,500.00',
                      trailingBadge: StatusPill(
                        label: 'On pace ✓',
                        color: Color(0xFF0F8A5F),
                        backgroundColor: Color(0xFFE6F6EF),
                      ),
                      progress: 0.85,
                    ),
                    CompactListRow(
                      icon: Icons.credit_card_outlined,
                      title: 'Maybank Visa Platinum Card',
                      titleBadge: StatusPill(
                        label: 'Focus',
                        color: Color(0xFF4F46E5),
                        backgroundColor: Color(0xFFEEF2FF),
                        icon: Icons.bolt_rounded,
                      ),
                      subtitle: 'Min RM 750 · 2 yr 4 mo',
                      trailingPrimary: 'RM 24,500.00',
                      trailingBadge: StatusPill(
                        label: 'RM 750 due',
                        color: Color(0xFFB45309),
                        backgroundColor: Color(0xFFFEF3C7),
                      ),
                      trailingWidget: Icon(Icons.chevron_right_rounded, size: 18),
                      progress: 0.4,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
      _expectNoLayoutErrors(
        errors,
        'CompactListRow long title + badge 320x640 @1.3x',
      );
    });
  });
}
