import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rminder_app/main.dart';
import 'package:rminder_app/theme/app_theme.dart';
import 'package:rminder_app/widgets/overview_hero_card.dart';

void main() {
  testWidgets('App shell renders main navigation and switches tabs cleanly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.byType(MainScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Budget'), findsWidgets);
    expect(find.text('Transactions'), findsWidgets);
    expect(find.text('Savings'), findsWidgets);
    expect(find.text('Liabilities'), findsWidgets);
    expect(find.text('Report'), findsWidgets);

    // Switch through every tab to ensure all pages render without layout issues
    await tester.tap(find.text('Transactions').last);
    await tester.pumpAndSettle();
    expect(find.text('Activity'), findsOneWidget);

    await tester.tap(find.text('Savings').last);
    await tester.pumpAndSettle();
    expect(find.text('Savings Funds'), findsOneWidget);

    await tester.tap(find.text('Liabilities').last);
    await tester.pumpAndSettle();
    expect(find.text('Liability Accounts'), findsOneWidget);

    await tester.tap(find.text('Report').last);
    await tester.pumpAndSettle();
    expect(find.text('Budget Allocation'), findsOneWidget);
  });

  testWidgets('OverviewHeroCard renders in light and dark themes without overflow', (
    WidgetTester tester,
  ) async {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: OverviewHeroCard(
                title: 'Budget Overview',
                income: 12500.00,
                planned: 10000.00,
                unallocated: 2500.00,
                spent: 4250.50,
                remaining: 5749.50,
                progress: 0.425,
                isOverBudget: false,
                isBalanced: false,
                isUnderAllocated: true,
                alerts: [
                  OverviewAlert(
                    message: '₹2500.00 is still unallocated.',
                    severity: OverviewAlertSeverity.warning,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Budget Overview'), findsOneWidget);
      expect(find.text('On Track'), findsOneWidget);
      expect(find.text('Planned'), findsOneWidget);
      expect(find.text('Unallocated'), findsOneWidget);
      expect(find.text('Spent'), findsOneWidget);
      expect(find.text('Remaining'), findsOneWidget);
      expect(find.text('43% used'), findsOneWidget);
    }
  });
}
