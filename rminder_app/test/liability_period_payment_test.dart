import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rminder_app/db/rminder_database.dart';
import 'package:rminder_app/models/models.dart' as models;
import 'package:rminder_app/providers/app_state.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await RMinderDatabase.instance.close();
    final dbDir = await sqflite.getDatabasesPath();
    final dbPath = p.join(dbDir, 'rminder.db');
    for (final file in [
      File(dbPath),
      File('$dbPath-wal'),
      File('$dbPath-shm'),
    ]) {
      if (await file.exists()) await file.delete();
    }
  });

  tearDown(() async {
    await RMinderDatabase.instance.close();
  });

  test(
    'computePaidByLiabilityForPeriod excludes payments from previous period in the same calendar month',
    () {
      final liabilities = [
        models.Liability(
          id: 1,
          name: 'Car Loan',
          balance: 10000,
          planned: 500,
          budgetCategoryId: 10,
        ),
      ];
      final periodStart = DateTime(2026, 12, 10, 18, 0, 0);
      final periodEndExclusive = DateTime(2026, 12, 13, 0, 0, 0);
      final transactions = [
        // Earlier in December (previous closed period)
        models.Transaction(
          id: 1,
          categoryId: 10,
          amount: 500,
          date: DateTime(2026, 12, 2, 12, 0, 0),
          note: 'Debt payment: Car Loan',
        ),
        // Earlier on the exact close day before periodStart
        models.Transaction(
          id: 2,
          categoryId: 10,
          amount: 100,
          date: DateTime(2026, 12, 10, 9, 0, 0),
          note: 'Debt payment: Car Loan',
        ),
        // Legacy period-close sweep stamped exactly at periodStart
        models.Transaction(
          id: 3,
          categoryId: 10,
          amount: 250,
          date: periodStart,
          note: 'Period close payment (November 2026) - Car Loan',
        ),
      ];

      final paid = AppState.computePaidByLiabilityForPeriod(
        liabilities: liabilities,
        transactions: transactions,
        periodStart: periodStart,
        periodEndExclusive: periodEndExclusive,
      );

      expect(paid[1], 0.0);
    },
  );

  test(
    'computePaidByLiabilityForPeriod counts payments across calendar month boundary within active period',
    () {
      final liabilities = [
        models.Liability(
          id: 1,
          name: 'Car Loan',
          balance: 10000,
          planned: 500,
          budgetCategoryId: 10,
        ),
      ];
      // Active period started Nov 25 and runs through Dec 12
      final periodStart = DateTime(2026, 11, 25, 19, 0, 0);
      final periodEndExclusive = DateTime(2026, 12, 13, 0, 0, 0);
      final transactions = [
        // Previous period (Nov 20) — should NOT count
        models.Transaction(
          id: 1,
          categoryId: 10,
          amount: 500,
          date: DateTime(2026, 11, 20, 10, 0, 0),
        ),
        // Active period payment made in December — SHOULD count
        models.Transaction(
          id: 2,
          categoryId: 10,
          amount: 300,
          date: DateTime(2026, 12, 5, 14, 0, 0),
        ),
      ];

      final paid = AppState.computePaidByLiabilityForPeriod(
        liabilities: liabilities,
        transactions: transactions,
        periodStart: periodStart,
        periodEndExclusive: periodEndExclusive,
      );

      expect(paid[1], 300.0);
    },
  );

  test(
    'closePeriodAtomic payDebt sweep does not mark debt as paid in the newly opened period',
    () async {
      final dbApi = RMinderDatabase.instance;
      final debtCatId = await dbApi.ensureDebtCategory('Car Loan', planned: 500);
      final liabId = await dbApi.insertLiability(
        models.Liability(
          name: 'Car Loan',
          balance: 5000,
          planned: 500,
          budgetCategoryId: debtCatId,
        ),
      );
      final liab = models.Liability(
        id: liabId,
        name: 'Car Loan',
        balance: 5000,
        planned: 500,
        budgetCategoryId: debtCatId,
      );

      final periodStart = DateTime(2026, 12, 1);
      final closeAt = DateTime(2026, 12, 10, 18, 0, 0);
      final nextStart = closeAt;

      // Pay minimum in the old period
      await dbApi.insertTransaction(
        models.Transaction(
          categoryId: debtCatId,
          amount: 500,
          date: DateTime(2026, 12, 3, 10, 0, 0),
          note: 'Debt payment: Car Loan',
        ),
      );

      await dbApi.closePeriodAtomic(
        periodStart: periodStart,
        closeAt: closeAt,
        nextStart: nextStart,
        action: 'payDebt',
        totalLeftover: 600,
        transferCategoryId: debtCatId,
        transferNote: 'Period close payment (December 2026) - Car Loan',
        categories: [
          models.BudgetCategory(
            id: debtCatId,
            name: 'Car Loan',
            budgetLimit: 500,
            spent: 500,
            inBudget: true,
          ),
        ],
        incomeSources: const [],
        liabilities: [liab],
        sinkingFunds: const [],
        spentByCategory: {debtCatId: 500},
        paidByLiabilityId: {liabId: 500},
        contributedByFundId: const {},
      );

      final endExclusive = DateTime(2026, 12, 13, 0, 0, 0);
      final dbPaidInNewPeriod = await dbApi.sumPaidForLiabilityInPeriod(
        liabId,
        periodStart: nextStart,
        periodEndExclusive: endExclusive,
      );
      expect(dbPaidInNewPeriod, 0.0);

      final allTxns = await dbApi.getTransactions();
      final statePaidInNewPeriod = AppState.computePaidByLiabilityForPeriod(
        liabilities: [liab],
        transactions: allTxns,
        periodStart: nextStart,
        periodEndExclusive: endExclusive,
      );
      expect(statePaidInNewPeriod[liabId], 0.0);
    },
  );
}
