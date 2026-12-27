import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/models.dart' as models;

class RMinderDatabase {
  static final RMinderDatabase instance = RMinderDatabase._init();
  static Database? _database;
  static Future<Database>? _openingFuture;

  RMinderDatabase._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _openingFuture ??= _initDB('rminder.db')
        .then((db) {
          _database = db;
          return db;
        })
        .whenComplete(() {
          _openingFuture = null;
        });
    return _openingFuture!;
  }

  Future<void> _ensurePerformanceIndexes(Database db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_category ON transactions(categoryId)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_transactions_date ON transactions(date)',
    );
  }

  Future<Database> _initDB(String fileName) async {
    final dbDir = await getDatabasesPath();
    final fullPath = join(dbDir, fileName);
    return await openDatabase(
      fullPath,
      version: 14,
      onOpen: (db) async {
        await _ensurePerformanceIndexes(db);
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE categories (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            budget_limit REAL NOT NULL,
            spent REAL NOT NULL,
            in_budget INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE transactions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            categoryId INTEGER NOT NULL,
            amount REAL NOT NULL,
            date TEXT NOT NULL,
            note TEXT,
            FOREIGN KEY (categoryId) REFERENCES categories (id)
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS income_sources (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            amount REAL NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS liabilities (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            balance REAL NOT NULL,
            planned REAL NOT NULL,
            budgetCategoryId INTEGER NOT NULL,
            is_archived INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (budgetCategoryId) REFERENCES categories (id)
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS extra_payments (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            liabilityId INTEGER NOT NULL,
            amount REAL NOT NULL,
            date TEXT NOT NULL,
            transactionId INTEGER,
            FOREIGN KEY (liabilityId) REFERENCES liabilities (id),
            FOREIGN KEY (transactionId) REFERENCES transactions (id)
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS closed_months (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            month_start TEXT NOT NULL UNIQUE,
            closed_at TEXT NOT NULL,
            action TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS sinking_funds (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            target_amount REAL NOT NULL,
            balance REAL NOT NULL,
            monthly_contribution REAL NOT NULL,
            budgetCategoryId INTEGER,
            FOREIGN KEY (budgetCategoryId) REFERENCES categories (id)
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS budget_snapshots (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            period_start TEXT NOT NULL,
            category_id INTEGER NOT NULL,
            category_name TEXT NOT NULL,
            budget_limit REAL NOT NULL,
            UNIQUE(period_start, category_id)
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_budget_snapshots_period ON budget_snapshots(period_start)',
        );
        await db.execute('''
          CREATE TABLE IF NOT EXISTS income_snapshots (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            period_start TEXT NOT NULL,
            source_name TEXT NOT NULL,
            amount REAL NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_income_snapshots_period ON income_snapshots(period_start)',
        );
        await db.execute('''
          CREATE TABLE IF NOT EXISTS spending_snapshots (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            period_start TEXT NOT NULL,
            category_id INTEGER NOT NULL,
            category_name TEXT NOT NULL,
            spent REAL NOT NULL,
            UNIQUE(period_start, category_id)
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_spending_snapshots_period ON spending_snapshots(period_start)',
        );
        await db.execute('''
          CREATE TABLE IF NOT EXISTS liability_snapshots (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            period_start TEXT NOT NULL,
            liability_id INTEGER NOT NULL,
            liability_name TEXT NOT NULL,
            category_id INTEGER NOT NULL,
            planned REAL NOT NULL,
            paid REAL NOT NULL,
            UNIQUE(period_start, liability_id)
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_liability_snapshots_period ON liability_snapshots(period_start)',
        );
        await db.execute('''
          CREATE TABLE IF NOT EXISTS fund_snapshots (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            period_start TEXT NOT NULL,
            fund_id INTEGER NOT NULL,
            fund_name TEXT NOT NULL,
            category_id INTEGER,
            monthly_contribution REAL NOT NULL,
            contributed REAL NOT NULL,
            UNIQUE(period_start, fund_id)
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_fund_snapshots_period ON fund_snapshots(period_start)',
        );
        await db.execute('''
          CREATE TABLE IF NOT EXISTS category_carryovers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            period_start TEXT NOT NULL,
            source_period_start TEXT NOT NULL,
            category_id INTEGER,
            category_name TEXT NOT NULL,
            amount REAL NOT NULL,
            is_applied INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_category_carryovers_period ON category_carryovers(period_start)',
        );
        await _ensurePerformanceIndexes(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS income_sources (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              amount REAL NOT NULL
            )
          ''');
        }
        if (oldVersion < 3) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS liabilities (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              balance REAL NOT NULL,
              planned REAL NOT NULL,
              budgetCategoryId INTEGER NOT NULL,
              FOREIGN KEY (budgetCategoryId) REFERENCES categories (id)
            )
          ''');
        }
        if (oldVersion < 4) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS extra_payments (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              liabilityId INTEGER NOT NULL,
              amount REAL NOT NULL,
              date TEXT NOT NULL,
              transactionId INTEGER,
              FOREIGN KEY (liabilityId) REFERENCES liabilities (id),
              FOREIGN KEY (transactionId) REFERENCES transactions (id)
            )
          ''');
        }
        if (oldVersion < 5) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS closed_months (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              month_start TEXT NOT NULL UNIQUE,
              closed_at TEXT NOT NULL,
              action TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 6) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS sinking_funds (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              target_amount REAL NOT NULL,
              balance REAL NOT NULL,
              monthly_contribution REAL NOT NULL,
              budgetCategoryId INTEGER,
              FOREIGN KEY (budgetCategoryId) REFERENCES categories (id)
            )
          ''');
        }
        if (oldVersion < 7) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS settings (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
        }
        if (oldVersion < 8) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS budget_snapshots (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              period_start TEXT NOT NULL,
              category_id INTEGER NOT NULL,
              category_name TEXT NOT NULL,
              budget_limit REAL NOT NULL,
              UNIQUE(period_start, category_id)
            )
          ''');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_budget_snapshots_period ON budget_snapshots(period_start)',
          );
        }
        if (oldVersion < 9) {
          // Add is_archived column to existing liabilities table
          await db.execute(
            'ALTER TABLE liabilities ADD COLUMN is_archived INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 10) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS income_snapshots (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              period_start TEXT NOT NULL,
              source_name TEXT NOT NULL,
              amount REAL NOT NULL
            )
          ''');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_income_snapshots_period ON income_snapshots(period_start)',
          );
        }
        if (oldVersion < 11) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS spending_snapshots (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              period_start TEXT NOT NULL,
              category_id INTEGER NOT NULL,
              category_name TEXT NOT NULL,
              spent REAL NOT NULL,
              UNIQUE(period_start, category_id)
            )
          ''');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_spending_snapshots_period ON spending_snapshots(period_start)',
          );
          await db.execute('''
            CREATE TABLE IF NOT EXISTS liability_snapshots (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              period_start TEXT NOT NULL,
              liability_id INTEGER NOT NULL,
              liability_name TEXT NOT NULL,
              category_id INTEGER NOT NULL,
              planned REAL NOT NULL,
              paid REAL NOT NULL,
              UNIQUE(period_start, liability_id)
            )
          ''');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_liability_snapshots_period ON liability_snapshots(period_start)',
          );
          await db.execute('''
            CREATE TABLE IF NOT EXISTS fund_snapshots (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              period_start TEXT NOT NULL,
              fund_id INTEGER NOT NULL,
              fund_name TEXT NOT NULL,
              category_id INTEGER,
              monthly_contribution REAL NOT NULL,
              contributed REAL NOT NULL,
              UNIQUE(period_start, fund_id)
            )
          ''');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_fund_snapshots_period ON fund_snapshots(period_start)',
          );
        }
        if (oldVersion < 12) {
          await db.execute(
            'ALTER TABLE categories ADD COLUMN in_budget INTEGER NOT NULL DEFAULT 1',
          );
        }
        if (oldVersion < 13) {
          // Recover missing categories from budget_snapshots
          await db.execute("""
            INSERT INTO categories (id, name, budget_limit, spent, in_budget)
            SELECT DISTINCT category_id, category_name, 0, 0, 0 
            FROM budget_snapshots 
            WHERE category_id NOT IN (SELECT id FROM categories)
          """);

          // Recover missing categories from spending_snapshots
          await db.execute("""
            INSERT INTO categories (id, name, budget_limit, spent, in_budget)
            SELECT DISTINCT category_id, category_name, 0, 0, 0 
            FROM spending_snapshots 
            WHERE category_id NOT IN (SELECT id FROM categories)
          """);

          // Recover any remaining from transactions directly
          await db.execute("""
            INSERT INTO categories (id, name, budget_limit, spent, in_budget)
            SELECT DISTINCT categoryId, 'Recovered Category ' || CAST(categoryId AS TEXT), 0, 0, 0 
            FROM transactions 
            WHERE categoryId NOT IN (SELECT id FROM categories)
          """);
        }
        if (oldVersion < 14) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS category_carryovers (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              period_start TEXT NOT NULL,
              source_period_start TEXT NOT NULL,
              category_id INTEGER,
              category_name TEXT NOT NULL,
              amount REAL NOT NULL,
              is_applied INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_category_carryovers_period ON category_carryovers(period_start)',
          );
        }
      },
    );
  }

  // CRUD for BudgetCategory
  Future<int> insertCategory(models.BudgetCategory category) async {
    final db = await instance.database;
    return await db.insert('categories', category.toMap());
  }

  Future<List<models.BudgetCategory>> getCategories() async {
    final db = await instance.database;
    final result = await db.query('categories');
    return result.map((map) => models.BudgetCategory.fromMap(map)).toList();
  }

  Future<int> updateCategory(models.BudgetCategory category) async {
    final db = await instance.database;
    return await db.update(
      'categories',
      category.toMap(),
      where: 'id = ?',
      whereArgs: [category.id],
    );
  }

  Future<int> deleteCategory(int id) async {
    final db = await instance.database;
    return await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCategoryCascade(int categoryId) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      await txn.delete(
        'transactions',
        where: 'categoryId = ?',
        whereArgs: [categoryId],
      );
      await txn.delete('categories', where: 'id = ?', whereArgs: [categoryId]);
    });
  }

  // CRUD for Transaction
  Future<int> insertTransaction(models.Transaction txn) async {
    final db = await instance.database;
    int insertedId = -1;
    await db.transaction((txnDb) async {
      insertedId = await txnDb.insert('transactions', txn.toMap());
      // If this category is linked to a liability, reduce its balance by txn.amount
      await _adjustLiabilityBalanceForCategory(
        txnDb,
        txn.categoryId,
        -txn.amount,
      );
      // If this category is linked to a sinking fund, increase its balance by txn.amount
      await _adjustSinkingFundBalanceForCategory(
        txnDb,
        txn.categoryId,
        txn.amount,
      );
      await _updateCategorySpent(txn.categoryId, txnDb);
    });
    return insertedId;
  }

  Future<List<models.Transaction>> getTransactions() async {
    final db = await instance.database;
    final result = await db.query('transactions');
    return result.map((map) => models.Transaction.fromMap(map)).toList();
  }

  Future<int> updateTransaction(models.Transaction txn) async {
    final db = await instance.database;
    int rows = 0;
    await db.transaction((txnDb) async {
      // Load the existing transaction to compute adjustments
      final prevList = await txnDb.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [txn.id],
      );
      Map<String, Object?>? prev;
      if (prevList.isNotEmpty) prev = prevList.first;

      rows = await txnDb.update(
        'transactions',
        txn.toMap(),
        where: 'id = ?',
        whereArgs: [txn.id],
      );

      if (prev != null) {
        final prevCategoryId = prev['categoryId'] as int;
        final prevAmount = (prev['amount'] as num).toDouble();

        if (prevCategoryId == txn.categoryId) {
          // Same category; net change is new - old
          final delta =
              txn.amount - prevAmount; // positive means increased spend
          await _adjustLiabilityBalanceForCategory(
            txnDb,
            txn.categoryId,
            -delta,
          );
          await _adjustSinkingFundBalanceForCategory(
            txnDb,
            txn.categoryId,
            delta,
          );
          await _updateCategorySpent(txn.categoryId, txnDb);
        } else {
          // Different categories; revert old, apply new
          await _adjustLiabilityBalanceForCategory(
            txnDb,
            prevCategoryId,
            prevAmount,
          );
          await _adjustSinkingFundBalanceForCategory(
            txnDb,
            prevCategoryId,
            -prevAmount,
          );
          await _updateCategorySpent(prevCategoryId, txnDb);

          await _adjustLiabilityBalanceForCategory(
            txnDb,
            txn.categoryId,
            -txn.amount,
          );
          await _adjustSinkingFundBalanceForCategory(
            txnDb,
            txn.categoryId,
            txn.amount,
          );
          await _updateCategorySpent(txn.categoryId, txnDb);
        }
      } else {
        // No previous? Just update spent on target category
        await _updateCategorySpent(txn.categoryId, txnDb);
      }
    });
    return rows;
  }

  Future<int> deleteTransaction(int id) async {
    final db = await instance.database;
    int rows = 0;
    await db.transaction((txnDb) async {
      // Find the transaction to get its details
      final txnList = await txnDb.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
      );
      int? categoryId;
      double? amount;
      if (txnList.isNotEmpty) {
        final t = txnList.first;
        categoryId = t['categoryId'] as int?;
        amount = (t['amount'] as num).toDouble();
      }
      rows = await txnDb.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
      );
      await txnDb.delete(
        'extra_payments',
        where: 'transactionId = ?',
        whereArgs: [id],
      );
      if (categoryId != null && amount != null) {
        // Deleting a transaction should add back to liability balance if it was a payment
        await _adjustLiabilityBalanceForCategory(txnDb, categoryId, amount);
        // And subtract from sinking fund balance if it was a contribution
        await _adjustSinkingFundBalanceForCategory(txnDb, categoryId, -amount);
        await _updateCategorySpent(categoryId, txnDb);
      }
    });
    return rows;
  }

  Future<bool> hasTransactionsForCategory(int categoryId) async {
    final db = await instance.database;
    final result = await db.query(
      'transactions',
      where: 'categoryId = ?',
      whereArgs: [categoryId],
    );
    return result.isNotEmpty;
  }

  Future<void> _updateCategorySpent(int categoryId, DatabaseExecutor db) async {
    // Sum all transactions for this category
    final result = await db.rawQuery(
      'SELECT SUM(amount) as total FROM transactions WHERE categoryId = ?',
      [categoryId],
    );
    final total = (result.first['total'] ?? 0) as num;
    await db.update(
      'categories',
      {'spent': total},
      where: 'id = ?',
      whereArgs: [categoryId],
    );
  }

  // Helper: Adjust liability balance by delta for a category if it maps to a liability.
  // delta < 0 reduces balance (payment). delta > 0 increases balance (undo payment).
  Future<void> _adjustLiabilityBalanceForCategory(
    DatabaseExecutor db,
    int categoryId,
    double delta,
  ) async {
    // Find the liability linked to this category
    final liabs = await db.query(
      'liabilities',
      where: 'budgetCategoryId = ?',
      whereArgs: [categoryId],
    );
    Map<String, Object?>? liab;
    if (liabs.isNotEmpty) {
      liab = liabs.first;
    } else {
      // Fallback: try to auto-link by name if a liability with the same name as the category exists
      final cats = await db.query(
        'categories',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [categoryId],
      );
      if (cats.isNotEmpty) {
        final catName = cats.first['name'] as String;
        final byName = await db.query(
          'liabilities',
          where: 'name = ?',
          whereArgs: [catName],
        );
        if (byName.length == 1) {
          liab = byName.first;
          // Link this liability to the category for future operations
          await db.update(
            'liabilities',
            {'budgetCategoryId': categoryId},
            where: 'id = ?',
            whereArgs: [liab['id']],
          );
        }
      }
    }
    if (liab == null) return;
    final current = (liab['balance'] as num).toDouble();
    double next = current + delta;
    if (next < 0) next = 0;
    await db.update(
      'liabilities',
      {'balance': next},
      where: 'id = ?',
      whereArgs: [liab['id']],
    );
  }

  // Helper: Adjust sinking fund balance by delta for a category if it maps to a sinking fund.
  // delta > 0 increases balance (contribution). delta < 0 decreases balance (undo).
  Future<void> _adjustSinkingFundBalanceForCategory(
    DatabaseExecutor db,
    int categoryId,
    double delta,
  ) async {
    // Find the sinking fund linked to this category
    final funds = await db.query(
      'sinking_funds',
      where: 'budgetCategoryId = ?',
      whereArgs: [categoryId],
    );
    Map<String, Object?>? fund;
    if (funds.isNotEmpty) {
      fund = funds.first;
    } else {
      // Fallback: try to auto-link by same name as category
      final cats = await db.query(
        'categories',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [categoryId],
      );
      if (cats.isNotEmpty) {
        final catName = cats.first['name'] as String;
        final byName = await db.query(
          'sinking_funds',
          where: 'name = ?',
          whereArgs: [catName],
        );
        if (byName.length == 1) {
          fund = byName.first;
          await db.update(
            'sinking_funds',
            {'budgetCategoryId': categoryId},
            where: 'id = ?',
            whereArgs: [fund['id']],
          );
        }
      }
    }
    if (fund == null) return;
    final current = (fund['balance'] as num).toDouble();
    final target = (fund['target_amount'] as num).toDouble();
    double next = current + delta;
    if (next < 0) next = 0;
    if (next > target) next = target;
    await db.update(
      'sinking_funds',
      {'balance': next},
      where: 'id = ?',
      whereArgs: [fund['id']],
    );
  }

  Future<void> deleteTransactionsForCategory(int categoryId) async {
    final db = await instance.database;
    await db.delete(
      'transactions',
      where: 'categoryId = ?',
      whereArgs: [categoryId],
    );
  }

  // CRUD for IncomeSource
  Future<int> insertIncomeSource(models.IncomeSource income) async {
    final db = await instance.database;
    return await db.insert('income_sources', income.toMap());
  }

  Future<List<models.IncomeSource>> getIncomeSources() async {
    final db = await instance.database;
    final result = await db.query('income_sources');
    return result.map((map) => models.IncomeSource.fromMap(map)).toList();
  }

  Future<int> updateIncomeSource(models.IncomeSource income) async {
    final db = await instance.database;
    if (income.id == null) return 0;
    return await db.update(
      'income_sources',
      income.toMap(),
      where: 'id = ?',
      whereArgs: [income.id],
    );
  }

  Future<int> deleteIncomeSource(int id) async {
    final db = await instance.database;
    return await db.delete('income_sources', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------- Budget Snapshots ----------------
  Future<void> saveBudgetSnapshotForPeriod(
    DateTime periodStart,
    List<models.BudgetCategory> categories,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    await db.transaction((txn) async {
      for (final c in categories) {
        if (c.id == null) continue;
        await txn.insert('budget_snapshots', {
          'period_start': ps,
          'category_id': c.id,
          'category_name': c.name,
          'budget_limit': c.budgetLimit,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<models.BudgetSnapshot>> getBudgetSnapshotsFor(
    DateTime periodStart,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    final rows = await db.query(
      'budget_snapshots',
      where: 'period_start = ?',
      whereArgs: [ps],
    );
    return rows.map((m) => models.BudgetSnapshot.fromMap(m)).toList();
  }

  Future<Map<int, models.BudgetSnapshot>> getBudgetSnapshotMapFor(
    DateTime periodStart,
  ) async {
    final snaps = await getBudgetSnapshotsFor(periodStart);
    return {for (final s in snaps) s.categoryId: s};
  }

  // Backfill budget snapshots for all closed periods that don't have snapshots yet.
  // Uses the current category budgets as a baseline (best effort for historical data).
  Future<void> backfillBudgetSnapshots() async {
    final db = await instance.database;
    final closed = await getClosedMonths();
    final categories = await getCategories();
    for (final period in closed) {
      final ps = DateTime(
        period.year,
        period.month,
        period.day,
      ).toIso8601String();
      // Check if this period already has snapshots
      final existing = await db.query(
        'budget_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
        limit: 1,
      );
      if (existing.isNotEmpty) continue; // already has snapshots
      // Snapshot current categories for this period (best we can do for historical data)
      for (final c in categories) {
        if (c.id == null) continue;
        await db.insert('budget_snapshots', {
          'period_start': ps,
          'category_id': c.id,
          'category_name': c.name,
          'budget_limit': c.budgetLimit,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
  }

  Future close() async {
    if (_openingFuture != null) {
      try {
        await _openingFuture;
      } catch (_) {}
    }
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
    _openingFuture = null;
  }

  // CRUD for Liability
  Future<int> insertLiability(models.Liability liability) async {
    final db = await instance.database;
    return await db.insert('liabilities', liability.toMap());
  }

  Future<List<models.Liability>> getLiabilities() async {
    final db = await instance.database;
    final result = await db.query(
      'liabilities',
      where: 'is_archived = ?',
      whereArgs: [0],
    );
    return result.map((m) => models.Liability.fromMap(m)).toList();
  }

  Future<List<models.Liability>> getAllLiabilities() async {
    final db = await instance.database;
    final result = await db.query('liabilities');
    return result.map((m) => models.Liability.fromMap(m)).toList();
  }

  Future<int> updateLiability(models.Liability liability) async {
    final db = await instance.database;
    return await db.transaction((txn) async {
      final result = await txn.update(
        'liabilities',
        liability.toMap(),
        where: 'id = ?',
        whereArgs: [liability.id],
      );
      // Keep the linked budget category aligned with the liability:
      // - name updated to match liability name (so Transactions filter shows new name)
      // - budget_limit updated to liability.planned
      await txn.update(
        'categories',
        {'name': liability.name, 'budget_limit': liability.planned},
        where: 'id = ?',
        whereArgs: [liability.budgetCategoryId],
      );
      return result;
    });
  }

  Future<int> deleteLiability(int id) async {
    final db = await instance.database;
    return await db.delete('liabilities', where: 'id = ?', whereArgs: [id]);
  }

  // Delete liability and cascade: remove all transactions under its linked category,
  // delete the linked budget category, and finally the liability itself.
  Future<void> deleteLiabilityCascade(int liabilityId) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      final liabs = await txn.query(
        'liabilities',
        where: 'id = ?',
        whereArgs: [liabilityId],
      );
      if (liabs.isEmpty) return; // nothing to do
      final liab = liabs.first;
      final categoryId = liab['budgetCategoryId'] as int;
      // Delete transactions for the category
      await txn.delete(
        'transactions',
        where: 'categoryId = ?',
        whereArgs: [categoryId],
      );
      // Delete the category
      await txn.delete('categories', where: 'id = ?', whereArgs: [categoryId]);
      // Delete the liability
      await txn.delete(
        'liabilities',
        where: 'id = ?',
        whereArgs: [liabilityId],
      );
    });
  }

  // Ensure a debt budget category exists for this liability name, returns category id
  Future<int> ensureDebtCategory(
    String liabilityName, {
    double planned = 0,
  }) async {
    final db = await instance.database;
    // Try find existing category with same name (or a prefixed naming convention)
    final existing = await db.query(
      'categories',
      where: 'name = ?',
      whereArgs: [liabilityName],
    );
    if (existing.isNotEmpty) {
      return existing.first['id'] as int;
    }
    final id = await db.insert('categories', {
      'name': liabilityName,
      'budget_limit': planned,
      'spent': 0,
    });
    return id;
  }

  // Pay liability: deduct balance, log transaction in linked budget category, and update spent
  // Returns the created transaction id.
  Future<int> payLiability(models.Liability liability, double amount) async {
    final db = await instance.database;
    int txId = -1;
    await db.transaction((txn) async {
      final newBalance = (liability.balance - amount) < 0
          ? 0
          : (liability.balance - amount);
      // Update liability balance
      await txn.update(
        'liabilities',
        {'balance': newBalance},
        where: 'id = ?',
        whereArgs: [liability.id],
      );
      // Log transaction
      final t = models.Transaction(
        categoryId: liability.budgetCategoryId,
        amount: amount,
        date: DateTime.now(),
        note: 'Debt payment: ${liability.name}',
      );
      txId = await txn.insert('transactions', t.toMap());
      // Update category spent
      final result = await txn.rawQuery(
        'SELECT SUM(amount) as total FROM transactions WHERE categoryId = ?',
        [liability.budgetCategoryId],
      );
      final total = (result.first['total'] ?? 0) as num;
      await txn.update(
        'categories',
        {'spent': total},
        where: 'id = ?',
        whereArgs: [liability.budgetCategoryId],
      );
    });
    return txId;
  }

  // CRUD for SinkingFund
  Future<int> insertSinkingFund(models.SinkingFund fund) async {
    final db = await instance.database;
    return await db.insert('sinking_funds', fund.toMap());
  }

  Future<List<models.SinkingFund>> getSinkingFunds() async {
    final db = await instance.database;
    final rows = await db.query('sinking_funds');
    return rows.map((m) => models.SinkingFund.fromMap(m)).toList();
  }

  Future<int> updateSinkingFund(models.SinkingFund fund) async {
    final db = await instance.database;
    // Perform updates in a single transaction to keep entities consistent
    return await db.transaction((txn) async {
      final result = await txn.update(
        'sinking_funds',
        fund.toMap(),
        where: 'id = ?',
        whereArgs: [fund.id],
      );
      // Keep the linked budget category aligned:
      // - name matches the fund name (so filters show updated name)
      // - budget_limit matches monthly contribution
      if (fund.budgetCategoryId != null) {
        await txn.update(
          'categories',
          {'name': fund.name, 'budget_limit': fund.monthlyContribution},
          where: 'id = ?',
          whereArgs: [fund.budgetCategoryId],
        );
      }
      return result;
    });
  }

  Future<void> deleteSinkingFundCascade(int fundId) async {
    final db = await instance.database;
    await db.transaction((txn) async {
      final funds = await txn.query(
        'sinking_funds',
        where: 'id = ?',
        whereArgs: [fundId],
      );
      if (funds.isEmpty) return;
      final fund = funds.first;
      final categoryId = fund['budgetCategoryId'] as int?;
      if (categoryId != null) {
        await txn.delete(
          'transactions',
          where: 'categoryId = ?',
          whereArgs: [categoryId],
        );
        await txn.delete(
          'categories',
          where: 'id = ?',
          whereArgs: [categoryId],
        );
      }
      await txn.delete('sinking_funds', where: 'id = ?', whereArgs: [fundId]);
    });
  }

  // Ensure a savings budget category exists for this fund name, returns category id
  Future<int> ensureSavingsCategory(
    String fundName, {
    double monthly = 0,
  }) async {
    final db = await instance.database;
    final existing = await db.query(
      'categories',
      where: 'name = ?',
      whereArgs: [fundName],
    );
    if (existing.isNotEmpty) {
      return existing.first['id'] as int;
    }
    final id = await db.insert('categories', {
      'name': fundName,
      'budget_limit': monthly,
      'spent': 0,
    });
    return id;
  }

  // Contribute to a sinking fund: increase balance, log transaction in linked budget category, and update spent.
  Future<int> contributeToFund(models.SinkingFund fund, double amount) async {
    final db = await instance.database;
    int txId = -1;
    await db.transaction((txn) async {
      final remainingToTarget = (fund.targetAmount - fund.balance).clamp(
        0.0,
        double.infinity,
      );
      final actualContribution =
          amount > remainingToTarget ? remainingToTarget : amount;
      if (actualContribution <= 0) return;

      final newBalance = fund.balance + actualContribution;
      await txn.update(
        'sinking_funds',
        {'balance': newBalance},
        where: 'id = ?',
        whereArgs: [fund.id],
      );
      // Log transaction
      if (fund.budgetCategoryId != null) {
        final t = models.Transaction(
          categoryId: fund.budgetCategoryId!,
          amount: actualContribution,
          date: DateTime.now(),
        );
        txId = await txn.insert('transactions', t.toMap());
        // Update category spent
        final result = await txn.rawQuery(
          'SELECT SUM(amount) as total FROM transactions WHERE categoryId = ?',
          [fund.budgetCategoryId],
        );
        final total = (result.first['total'] ?? 0) as num;
        await txn.update(
          'categories',
          {'spent': total},
          where: 'id = ?',
          whereArgs: [fund.budgetCategoryId],
        );
      }
    });
    return txId;
  }

  // Spend from a sinking fund: decrease balance, log a negative transaction in the linked budget category, and update spent.
  // Returns the created transaction id (or -1 if no transaction written).
  Future<int> spendFromFund(
    models.SinkingFund fund,
    double amount, {
    String? note,
  }) async {
    final db = await instance.database;
    int txId = -1;
    await db.transaction((txn) async {
      // Clamp withdrawal to available balance
      final withdraw = (amount < 0 ? 0 : amount).toDouble();
      final newBalance = fund.balance - withdraw;
      final clamped = newBalance < 0 ? 0 : newBalance;
      await txn.update(
        'sinking_funds',
        {'balance': clamped},
        where: 'id = ?',
        whereArgs: [fund.id],
      );
      // Log transaction (negative amount) in linked category if present
      if (fund.budgetCategoryId != null) {
        final t = models.Transaction(
          categoryId: fund.budgetCategoryId!,
          amount: -withdraw,
          date: DateTime.now(),
          note: note ?? 'Fund withdrawal: ${fund.name}',
        );
        txId = await txn.insert('transactions', t.toMap());
        // Update category spent to reflect new sum
        final result = await txn.rawQuery(
          'SELECT SUM(amount) as total FROM transactions WHERE categoryId = ?',
          [fund.budgetCategoryId],
        );
        final total = (result.first['total'] ?? 0) as num;
        await txn.update(
          'categories',
          {'spent': total},
          where: 'id = ?',
          whereArgs: [fund.budgetCategoryId],
        );
      }
    });
    return txId;
  }

  // Sum contributions recorded for a fund for a given month
  // Only counts positive amounts (contributions), ignores withdrawals (negative amounts)
  Future<double> sumContributedForFundInMonth(
    int fundId,
    DateTime month,
  ) async {
    final db = await instance.database;
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    final funds = await db.query(
      'sinking_funds',
      columns: ['budgetCategoryId'],
      where: 'id = ?',
      whereArgs: [fundId],
    );
    if (funds.isEmpty) return 0;
    final catId = funds.first['budgetCategoryId'] as int?;
    if (catId == null) return 0;
    final result = await db.rawQuery(
      'SELECT SUM(amount) as total FROM transactions WHERE categoryId = ? AND date >= ? AND date < ? AND amount > 0',
      [catId, start.toIso8601String(), end.toIso8601String()],
    );
    final total = (result.first['total'] ?? 0) as num;
    return total.toDouble();
  }

  // Record an extra payment line (meta) linked to a liability (and optionally a transaction)
  Future<int> insertExtraPayment({
    required int liabilityId,
    required double amount,
    required DateTime date,
    int? transactionId,
  }) async {
    final db = await instance.database;
    return await db.insert('extra_payments', {
      'liabilityId': liabilityId,
      'amount': amount,
      'date': date.toIso8601String(),
      'transactionId': transactionId,
    });
  }

  // Sum of paid transactions for a liability within an exact period [periodStart, periodEndExclusive)
  Future<double> sumPaidForLiabilityInPeriod(
    int liabilityId, {
    required DateTime periodStart,
    required DateTime periodEndExclusive,
  }) async {
    final db = await instance.database;
    final liabs = await db.query(
      'liabilities',
      columns: ['budgetCategoryId'],
      where: 'id = ?',
      whereArgs: [liabilityId],
    );
    if (liabs.isEmpty) return 0;
    final catId = liabs.first['budgetCategoryId'] as int;
    final result = await db.rawQuery(
      'SELECT SUM(amount) as total FROM transactions WHERE categoryId = ? AND date >= ? AND date < ?',
      [
        catId,
        periodStart.toIso8601String(),
        periodEndExclusive.toIso8601String(),
      ],
    );
    final total = (result.first['total'] ?? 0) as num;
    return total.toDouble();
  }

  // Sum of paid transactions for a liability for a given calendar month
  Future<double> sumPaidForLiabilityInMonth(
    int liabilityId,
    DateTime month,
  ) async {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    return sumPaidForLiabilityInPeriod(
      liabilityId,
      periodStart: start,
      periodEndExclusive: end,
    );
  }

  // Sum of extra payments recorded for a liability in a given month
  Future<double> sumExtraForLiabilityInMonth(
    int liabilityId,
    DateTime month,
  ) async {
    final db = await instance.database;
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    final result = await db.rawQuery(
      'SELECT SUM(amount) as total FROM extra_payments WHERE liabilityId = ? AND date >= ? AND date < ?',
      [liabilityId, start.toIso8601String(), end.toIso8601String()],
    );
    final total = (result.first['total'] ?? 0) as num;
    return total.toDouble();
  }

  Future<void> closePeriodAtomic({
    required DateTime periodStart,
    required DateTime closeAt,
    required DateTime nextStart,
    required String action,
    required double totalLeftover,
    int? transferCategoryId,
    String? transferNote,
    double? carryIncome,
    required List<models.BudgetCategory> categories,
    required List<models.IncomeSource> incomeSources,
    required List<models.Liability> liabilities,
    required List<models.SinkingFund> sinkingFunds,
    required Map<int, double> spentByCategory,
    required Map<int, double> paidByLiabilityId,
    required Map<int, double> contributedByFundId,
  }) async {
    final db = await instance.database;
    final periodStartIso = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();

    await db.transaction((txn) async {
      if ((action == 'payDebt' || action == 'contributeFund') &&
          transferCategoryId == null) {
        throw ArgumentError('transferCategoryId is required for $action');
      }

      // Execute period-close transfer before snapshotting/auto-archiving so
      // closed-period snapshots and paid-off archiving stay consistent.
      final effectiveSpentByCategory = Map<int, double>.from(spentByCategory);
      final effectivePaidByLiabilityId = Map<int, double>.from(
        paidByLiabilityId,
      );
      final effectiveContributedByFundId = Map<int, double>.from(
        contributedByFundId,
      );

      if ((action == 'payDebt' || action == 'contributeFund') &&
          totalLeftover > 0.005) {
        // Timestamp strictly before closeAt/nextStart so this closing-period
        // transfer belongs to the closed period and never counts in the new one.
        final transferDate = closeAt.subtract(const Duration(milliseconds: 1));
        await txn.insert('transactions', {
          'categoryId': transferCategoryId,
          'amount': totalLeftover,
          'date': transferDate.toIso8601String(),
          'note': transferNote,
        });
        await _adjustLiabilityBalanceForCategory(
          txn,
          transferCategoryId!,
          -totalLeftover,
        );
        await _adjustSinkingFundBalanceForCategory(
          txn,
          transferCategoryId,
          totalLeftover,
        );
        await _updateCategorySpent(transferCategoryId, txn);

        effectiveSpentByCategory.update(
          transferCategoryId,
          (v) => v + totalLeftover,
          ifAbsent: () => totalLeftover,
        );
        if (action == 'payDebt') {
          for (final l in liabilities.where(
            (x) => !x.isArchived && x.budgetCategoryId == transferCategoryId,
          )) {
            if (l.id != null) {
              effectivePaidByLiabilityId.update(
                l.id!,
                (v) => v + totalLeftover,
                ifAbsent: () => totalLeftover,
              );
            }
          }
        } else if (action == 'contributeFund') {
          for (final f in sinkingFunds.where(
            (x) => x.budgetCategoryId == transferCategoryId,
          )) {
            if (f.id != null) {
              effectiveContributedByFundId.update(
                f.id!,
                (v) => v + totalLeftover,
                ifAbsent: () => totalLeftover,
              );
            }
          }
        }
      }

      final activeLiabs = liabilities.where((l) => !l.isArchived).toList();
      final activeDebtCatIds = activeLiabs
          .map((l) => l.budgetCategoryId)
          .toSet();
      final archivedDebtCatIds = liabilities
          .where((l) => l.isArchived)
          .map((l) => l.budgetCategoryId)
          .toSet();
      final fundCatIds = sinkingFunds
          .where((f) => f.budgetCategoryId != null)
          .map((f) => f.budgetCategoryId!)
          .toSet();

      // Snapshot active/in-budget categories (excludes removed & archived-debt cats).
      for (final c in categories) {
        if (c.id == null) continue;
        if (archivedDebtCatIds.contains(c.id!)) continue;
        final isActiveDebtOrFund =
            activeDebtCatIds.contains(c.id!) || fundCatIds.contains(c.id!);
        if (!c.inBudget && !isActiveDebtOrFund) continue;
        await txn.insert('budget_snapshots', {
          'period_start': periodStartIso,
          'category_id': c.id,
          'category_name': c.name,
          'budget_limit': c.budgetLimit,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Snapshot incomes (including any active carry-forward income for this period).
      await txn.delete(
        'income_snapshots',
        where: 'period_start = ?',
        whereArgs: [periodStartIso],
      );
      for (final source in incomeSources) {
        await txn.insert('income_snapshots', {
          'period_start': periodStartIso,
          'source_name': source.name,
          'amount': source.amount,
        });
      }
      double effectiveCarryIncome = carryIncome ?? 0.0;
      if (carryIncome == null) {
        final cy = periodStart.year.toString().padLeft(4, '0');
        final cm = periodStart.month.toString().padLeft(2, '0');
        final cd = periodStart.day.toString().padLeft(2, '0');
        final carryRows = await txn.query(
          'settings',
          where: 'key = ?',
          whereArgs: ['carry_income:$cy-$cm-$cd'],
          limit: 1,
        );
        if (carryRows.isNotEmpty) {
          effectiveCarryIncome =
              double.tryParse((carryRows.first['value'] as String?) ?? '') ??
              0.0;
        }
      }
      if (effectiveCarryIncome > 0.005) {
        await txn.insert('income_snapshots', {
          'period_start': periodStartIso,
          'source_name': 'Carry-forward',
          'amount': effectiveCarryIncome,
        });
      }

      // Snapshot spending by category (skips archived debts & inactive zero-spend cats).
      for (final c in categories) {
        if (c.id == null) continue;
        if (archivedDebtCatIds.contains(c.id!)) continue;
        final spent = effectiveSpentByCategory[c.id!] ?? 0.0;
        final isActiveDebtOrFund =
            activeDebtCatIds.contains(c.id!) || fundCatIds.contains(c.id!);
        if (!c.inBudget && !isActiveDebtOrFund && spent <= 0.005) continue;
        await txn.insert('spending_snapshots', {
          'period_start': periodStartIso,
          'category_id': c.id,
          'category_name': c.name,
          'spent': spent,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Snapshot active (non-archived) liabilities only.
      for (final liab in activeLiabs) {
        if (liab.id == null) continue;
        await txn.insert('liability_snapshots', {
          'period_start': periodStartIso,
          'liability_id': liab.id,
          'liability_name': liab.name,
          'category_id': liab.budgetCategoryId,
          'planned': liab.planned,
          'paid': effectivePaidByLiabilityId[liab.id!] ?? 0.0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Snapshot funds.
      for (final fund in sinkingFunds) {
        if (fund.id == null) continue;
        await txn.insert('fund_snapshots', {
          'period_start': periodStartIso,
          'fund_id': fund.id,
          'fund_name': fund.name,
          'category_id': fund.budgetCategoryId,
          'monthly_contribution': fund.monthlyContribution,
          'contributed': effectiveContributedByFundId[fund.id!] ?? 0.0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Auto-archive fully paid liabilities (including any paid off by the close sweep).
      await txn.update(
        'liabilities',
        {'is_archived': 1},
        where: 'is_archived = 0 AND balance <= 0.005',
      );

      if (action == 'carryIncome') {
        final y = nextStart.year.toString().padLeft(4, '0');
        final m = nextStart.month.toString().padLeft(2, '0');
        final d = nextStart.day.toString().padLeft(2, '0');
        final carryKey = 'carry_income:$y-$m-$d';
        await txn.insert('settings', {
          'key': carryKey,
          'value': totalLeftover.toStringAsFixed(2),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      if (action == 'carryByCategory') {
        final excludedCategoryIds = {
          ...activeDebtCatIds,
          ...archivedDebtCatIds,
          ...fundCatIds,
        };
        final nextPeriodIso = DateTime(
          nextStart.year,
          nextStart.month,
          nextStart.day,
        ).toIso8601String();
        await txn.delete(
          'category_carryovers',
          where: 'period_start = ?',
          whereArgs: [nextPeriodIso],
        );
        for (final c in categories.where((x) => x.id != null && x.inBudget)) {
          final categoryId = c.id!;
          if (excludedCategoryIds.contains(categoryId)) continue;
          final spent = effectiveSpentByCategory[categoryId] ?? 0.0;
          final amount = (c.budgetLimit - spent).clamp(0.0, double.infinity);
          if (amount <= 0.01) continue;
          await txn.insert('category_carryovers', {
            'period_start': nextPeriodIso,
            'source_period_start': periodStartIso,
            'category_id': categoryId,
            'category_name': c.name,
            'amount': amount,
            'is_applied': 0,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      await txn.insert('closed_months', {
        'month_start': periodStartIso,
        'closed_at': closeAt.toIso8601String(),
        'action': action,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);

      await txn.insert('settings', {
        'key': _activePeriodStartKey,
        'value': nextStart.toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  // Record that a month has been closed
  Future<int> insertClosedMonth({
    required DateTime monthStart,
    required String action,
    DateTime? closedAt,
  }) async {
    final db = await instance.database;
    // Store the provided period start day (respect user-defined reset day)
    final ms = DateTime(
      monthStart.year,
      monthStart.month,
      monthStart.day,
    ).toIso8601String();
    final closedAtTime = (closedAt ?? DateTime.now()).toIso8601String();
    return await db.insert('closed_months', {
      'month_start': ms,
      'closed_at': closedAtTime,
      'action': action,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<bool> isMonthClosed(DateTime monthStart) async {
    final db = await instance.database;
    final ms = DateTime(
      monthStart.year,
      monthStart.month,
      monthStart.day,
    ).toIso8601String();
    final rows = await db.query(
      'closed_months',
      where: 'month_start = ?',
      whereArgs: [ms],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<List<DateTime>> getClosedMonths() async {
    final db = await instance.database;
    final rows = await db.query('closed_months', columns: ['month_start']);
    return rows
        .map((r) => DateTime.parse((r['month_start'] as String)))
        .toSet()
        .toList()
      ..sort((a, b) => a.compareTo(b));
  }

  // Returns closed periods with both their start (date-only) and the actual close timestamp (full DateTime).
  // Each map contains keys: 'start' (DateTime, date-only) and 'closedAt' (DateTime, with time).
  Future<List<Map<String, DateTime>>> getClosedMonthsWithClosedAt() async {
    final db = await instance.database;
    final rows = await db.query(
      'closed_months',
      columns: ['month_start', 'closed_at'],
    );
    final list = <Map<String, DateTime>>[];
    for (final r in rows) {
      try {
        final ms0 = DateTime.parse((r['month_start'] as String));
        final ca0 = DateTime.parse((r['closed_at'] as String));
        final ms = DateTime(ms0.year, ms0.month, ms0.day);
        // Keep full timestamp for closedAt to support same-day period transitions
        list.add({'start': ms, 'closedAt': ca0});
      } catch (_) {
        // skip malformed rows
      }
    }
    list.sort((a, b) => a['start']!.compareTo(b['start']!));
    return list;
  }

  // Reopen a closed period by removing its closed_months entry and budget snapshots.
  // Note: Does NOT remove carry-forward or debt payment transactions - those remain as regular transactions.
  // Returns true if the period was reopened, false if it wasn't closed.
  Future<bool> reopenClosedPeriod(DateTime periodStart) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();

    return await db.transaction((txn) async {
      // Check if the period is actually closed
      final existing = await txn.query(
        'closed_months',
        where: 'month_start = ?',
        whereArgs: [ps],
        limit: 1,
      );
      if (existing.isEmpty) return false; // Not closed, nothing to reopen
      DateTime? closedAt;
      try {
        closedAt = DateTime.parse(
          (existing.first['closed_at'] as String?) ?? '',
        );
      } catch (_) {
        closedAt = null;
      }
      String? carryIncomeKey;
      String? nextPeriodIso;
      if (closedAt != null) {
        final y = closedAt.year.toString().padLeft(4, '0');
        final m = closedAt.month.toString().padLeft(2, '0');
        final d = closedAt.day.toString().padLeft(2, '0');
        carryIncomeKey = 'carry_income:$y-$m-$d';
        nextPeriodIso = DateTime(
          closedAt.year,
          closedAt.month,
          closedAt.day,
        ).toIso8601String();
      }

      // Delete the closed_months entry
      await txn.delete(
        'closed_months',
        where: 'month_start = ?',
        whereArgs: [ps],
      );

      // Delete snapshots for this period (user will see current/live values until they close again)
      await txn.delete(
        'budget_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
      );
      await txn.delete(
        'income_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
      );
      await txn.delete(
        'spending_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
      );
      await txn.delete(
        'liability_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
      );
      await txn.delete(
        'fund_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
      );
      if (carryIncomeKey != null) {
        await txn.delete(
          'settings',
          where: 'key = ?',
          whereArgs: [carryIncomeKey],
        );
      }
      if (nextPeriodIso != null) {
        await txn.delete(
          'category_carryovers',
          where: 'period_start = ?',
          whereArgs: [nextPeriodIso],
        );
      }

      return true;
    });
  }

  static const String _activePeriodStartKey = 'active_period_start';

  Future<DateTime?> getActivePeriodStart() async {
    final s = await getSetting(_activePeriodStartKey);
    if (s != null) {
      try {
        final d0 = DateTime.parse(s); // keep time component if present
        final d = d0;
        // For date-based comparisons, also derive a date-only version
        final dDate = DateTime(d.year, d.month, d.day);
        // Correction path: If the stored start equals "today" or is later than the
        // inferred start based on reset day, and there is activity earlier than d
        // in the same open period, backfill to the inferred start. This fixes an
        // upgrade case where the start was incorrectly set to the update day.
        try {
          final today0 = DateTime.now();
          final today = DateTime(today0.year, today0.month, today0.day);
          final resetDay = await getResetDay();
          // Infer a reset-day based start as a potential correction target
          final inferred = (today.day >= resetDay)
              ? DateTime(today.year, today.month, resetDay)
              : DateTime(
                  today.month == 1 ? today.year - 1 : today.year,
                  today.month == 1 ? 12 : today.month - 1,
                  resetDay,
                );

          // Do not allow correction to precede the most recent close. If a closed period exists,
          // the active period must be at least the day after the last closedAt.
          try {
            final closed = await getClosedMonthsWithClosedAt();
            if (closed.isNotEmpty) {
              final last = closed.last; // sorted asc
              final ca = last['closedAt']!;
              // Next period can start at the exact close timestamp (no day bump)
              final minActive = ca;
              if (inferred.isBefore(minActive)) {
                // Clamp inferred forward to the minimum allowed active start
                // so we never regress to earlier reset-day (e.g., 10 Oct) after a newer close exists.
                if (d.isBefore(minActive)) {
                  await setActivePeriodStart(minActive);
                  return minActive;
                }
                return d;
              }
            }
          } catch (_) {}
          // Only attempt correction if stored start is after inferred (or equals today)
          final shouldConsider = (dDate.isAfter(inferred)) || (dDate == today);
          if (shouldConsider) {
            // If there are earlier transactions in [inferred, d), then we likely need correction
            final db = await instance.database;
            final res = await db.rawQuery(
              'SELECT COUNT(*) as c FROM transactions WHERE date >= ? AND date < ?',
              [inferred.toIso8601String(), dDate.toIso8601String()],
            );
            final cnt = ((res.first['c']) as num?)?.toInt() ?? 0;
            if (cnt > 0) {
              await setActivePeriodStart(inferred);
              return inferred;
            }
          }
        } catch (_) {}
        return d;
      } catch (_) {
        // fallthrough to compute default below
      }
    }
    // If not set (first run after upgrade), infer a sensible default.
    // 1) If there are closed periods, start from the next period after the most recent close.
    try {
      final closed = await getClosedMonthsWithClosedAt();
      if (closed.isNotEmpty) {
        final last = closed.last; // sorted ascending
        final ca = last['closedAt']!;
        // Next active period begins at the close timestamp (same day) to support same-day closes
        final next = ca;
        await setActivePeriodStart(next);
        return next;
      }
    } catch (_) {
      // ignore and fallback to reset-day-based inference
    }
    // 2) Otherwise, infer based on reset day so the open period covers the current span.
    // This preserves the user's current period rather than resetting to "today".
    final today = DateTime.now();
    final resetDay = await getResetDay();
    DateTime start;
    if (today.day >= resetDay) {
      start = DateTime(today.year, today.month, resetDay);
    } else {
      // previous month
      final prevMonth = today.month == 1 ? 12 : (today.month - 1);
      final prevYear = today.month == 1 ? (today.year - 1) : today.year;
      start = DateTime(prevYear, prevMonth, resetDay);
    }
    // Persist the inferred value so future loads are consistent
    await setActivePeriodStart(start);
    return start;
  }

  Future<void> setActivePeriodStart(DateTime start) async {
    await setSetting(_activePeriodStartKey, start.toIso8601String());
  }

  // Settings helpers
  Future<void> setSetting(String key, String value) async {
    final db = await instance.database;
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> getSetting(String key) async {
    final db = await instance.database;
    final rows = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  Future<int> deleteSetting(String key) async {
    final db = await instance.database;
    return await db.delete('settings', where: 'key = ?', whereArgs: [key]);
  }

  Future<Map<String, String>> getAllSettings() async {
    final db = await instance.database;
    final rows = await db.query('settings');
    return {
      for (final row in rows)
        (row['key'] as String): (row['value'] as String),
    };
  }

  static const String _resetDayKey = 'reset_day';

  Future<void> setResetDay(int day) async {
    final clamped = day.clamp(1, 28);
    await setSetting(_resetDayKey, clamped.toString());
  }

  Future<int> getResetDay() async {
    final v = await getSetting(_resetDayKey);
    if (v == null) return 1;
    final parsed = int.tryParse(v);
    if (parsed == null) return 1;
    if (parsed < 1 || parsed > 28) return 1;
    return parsed;
  }

  Future<List<Map<String, dynamic>>> getCategoryCarryoversForPeriod(
    DateTime periodStart, {
    bool onlyPending = false,
  }) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    return await db.query(
      'category_carryovers',
      where: onlyPending
          ? 'period_start = ? AND is_applied = 0'
          : 'period_start = ?',
      whereArgs: [ps],
      orderBy: 'category_name COLLATE NOCASE ASC',
    );
  }

  Future<int> applyPendingCategoryCarryoversForPeriod(
    DateTime periodStart,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    return await db.transaction((txn) async {
      final rows = await txn.query(
        'category_carryovers',
        where: 'period_start = ? AND is_applied = 0',
        whereArgs: [ps],
      );
      if (rows.isEmpty) return 0;

      var applied = 0;
      for (final row in rows) {
        final id = row['id'] as int?;
        if (id == null) continue;
        final amount = ((row['amount'] ?? 0) as num).toDouble();
        if (amount <= 0.01) {
          await txn.update(
            'category_carryovers',
            {'is_applied': 1},
            where: 'id = ?',
            whereArgs: [id],
          );
          continue;
        }

        int? categoryId = row['category_id'] as int?;
        final categoryName = (row['category_name'] ?? 'Carried Category')
            .toString();
        final existing = categoryId == null
            ? const <Map<String, Object?>>[]
            : await txn.query(
                'categories',
                where: 'id = ?',
                whereArgs: [categoryId],
                limit: 1,
              );
        if (existing.isNotEmpty) {
          final currentLimit = ((existing.first['budget_limit'] ?? 0) as num)
              .toDouble();
          await txn.update(
            'categories',
            {'budget_limit': currentLimit + amount, 'in_budget': 1},
            where: 'id = ?',
            whereArgs: [categoryId],
          );
        } else {
          final insertedId = await txn.insert('categories', {
            'name': categoryName,
            'budget_limit': amount,
            'spent': 0,
            'in_budget': 1,
          });
          categoryId = insertedId;
        }

        await txn.update(
          'category_carryovers',
          {'is_applied': 1, 'category_id': categoryId},
          where: 'id = ?',
          whereArgs: [id],
        );
        applied += 1;
      }
      return applied;
    });
  }

  Future<int> applyBudgetTemplateFromPeriod({
    required DateTime templatePeriodStart,
    required List<models.Liability> liabilities,
    required List<models.SinkingFund> sinkingFunds,
  }) async {
    final db = await instance.database;
    final templateIso = DateTime(
      templatePeriodStart.year,
      templatePeriodStart.month,
      templatePeriodStart.day,
    ).toIso8601String();

    return await db.transaction((txn) async {
      final snapshots = await txn.query(
        'budget_snapshots',
        where: 'period_start = ?',
        whereArgs: [templateIso],
      );
      if (snapshots.isEmpty) return 0;

      final debtCategoryIds = liabilities
          .where((l) => !l.isArchived)
          .map((l) => l.budgetCategoryId)
          .toSet();
      final fundCategoryIds = sinkingFunds
          .where((f) => f.budgetCategoryId != null)
          .map((f) => f.budgetCategoryId!)
          .toSet();
      final excludedCategoryIds = {...debtCategoryIds, ...fundCategoryIds};

      final templateCategoryIds = <int>{};
      var touched = 0;
      for (final s in snapshots) {
        final categoryId = s['category_id'] as int;
        final name = (s['category_name'] as String?) ?? 'Category $categoryId';
        final limit = ((s['budget_limit'] ?? 0) as num).toDouble();
        if (excludedCategoryIds.contains(categoryId)) continue;

        templateCategoryIds.add(categoryId);
        final existing = await txn.query(
          'categories',
          where: 'id = ?',
          whereArgs: [categoryId],
          limit: 1,
        );
        if (existing.isEmpty) {
          await txn.insert('categories', {
            'id': categoryId,
            'name': name,
            'budget_limit': limit,
            'spent': 0,
            'in_budget': 1,
          });
        } else {
          await txn.update(
            'categories',
            {'name': name, 'budget_limit': limit, 'in_budget': 1},
            where: 'id = ?',
            whereArgs: [categoryId],
          );
        }
        touched += 1;
      }

      if (templateCategoryIds.isNotEmpty) {
        final allCategories = await txn.query('categories', columns: ['id']);
        for (final row in allCategories) {
          final id = row['id'] as int;
          if (excludedCategoryIds.contains(id)) continue;
          if (templateCategoryIds.contains(id)) continue;
          await txn.update(
            'categories',
            {'in_budget': 0},
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      }
      return touched;
    });
  }

  Future<String> createLocalBackup() async {
    final db = await instance.database;
    final dbDir = await getDatabasesPath();
    final backupDir = Directory(join(dbDir, 'backups'));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }

    final tables = <String>[
      'categories',
      'transactions',
      'income_sources',
      'liabilities',
      'extra_payments',
      'closed_months',
      'sinking_funds',
      'settings',
      'budget_snapshots',
      'income_snapshots',
      'spending_snapshots',
      'liability_snapshots',
      'fund_snapshots',
      'category_carryovers',
    ];
    final payload = <String, dynamic>{
      'schema_version': 14,
      'created_at': DateTime.now().toIso8601String(),
      'tables': <String, dynamic>{},
    };
    for (final table in tables) {
      payload['tables'][table] = await db.query(table);
    }

    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '')
        .replaceAll('.', '')
        .replaceAll('-', '');
    final filePath = join(backupDir.path, 'rminder_backup_$stamp.json');
    final file = File(filePath);
    await file.writeAsString(jsonEncode(payload));
    return file.path;
  }

  Future<String?> getLatestBackupPath() async {
    final dbDir = await getDatabasesPath();
    final backupDir = Directory(join(dbDir, 'backups'));
    if (!await backupDir.exists()) return null;
    final files =
        backupDir
            .listSync()
            .whereType<File>()
            .where(
              (f) =>
                  basename(f.path).startsWith('rminder_backup_') &&
                  f.path.endsWith('.json'),
            )
            .toList()
          ..sort((a, b) => b.path.compareTo(a.path));
    if (files.isEmpty) return null;
    return files.first.path;
  }

  Future<void> restoreFromLocalBackup(String backupPath) async {
    final db = await instance.database;
    final file = File(backupPath);
    if (!await file.exists()) {
      throw ArgumentError('Backup file not found: $backupPath');
    }
    final content = await file.readAsString();
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      throw ArgumentError('Invalid backup format.');
    }
    final tables = decoded['tables'];
    if (tables is! Map<String, dynamic>) {
      throw ArgumentError('Backup missing tables payload.');
    }

    final orderedTables = <String>[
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

    await db.transaction((txn) async {
      for (final table in orderedTables) {
        await txn.delete(table);
      }
      for (final table in orderedTables.reversed) {
        final rows = tables[table];
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is! Map) continue;
          final map = <String, Object?>{};
          row.forEach((key, value) {
            map[key.toString()] = value;
          });
          await txn.insert(
            table,
            map,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  // ---------------- Income Snapshots ----------------
  Future<void> saveIncomeSnapshotForPeriod(
    DateTime periodStart,
    List<models.IncomeSource> sources,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    await db.transaction((txn) async {
      // Replace any existing rows for this period to avoid duplicates
      await txn.delete(
        'income_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
      );
      for (final s in sources) {
        await txn.insert('income_snapshots', {
          'period_start': ps,
          'source_name': s.name,
          'amount': s.amount,
        });
      }
    });
  }

  Future<List<Map<String, dynamic>>> getIncomeSnapshotsFor(
    DateTime periodStart,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    return await db.query(
      'income_snapshots',
      where: 'period_start = ?',
      whereArgs: [ps],
    );
  }

  Future<double> getIncomeSnapshotSumFor(DateTime periodStart) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    final rows = await db.rawQuery(
      'SELECT SUM(amount) as total FROM income_snapshots WHERE period_start = ?',
      [ps],
    );
    final total = (rows.first['total'] ?? 0) as num;
    return total.toDouble();
  }

  // Backfill income snapshots for all closed periods that don't have them yet
  Future<void> backfillIncomeSnapshots() async {
    final db = await instance.database;
    final closed = await getClosedMonths();
    final incomes = await getIncomeSources();
    for (final period in closed) {
      final ps = DateTime(
        period.year,
        period.month,
        period.day,
      ).toIso8601String();
      final existing = await db.query(
        'income_snapshots',
        where: 'period_start = ?',
        whereArgs: [ps],
        limit: 1,
      );
      if (existing.isNotEmpty) continue;
      // Write one row per current income source
      await db.transaction((txn) async {
        for (final s in incomes) {
          await txn.insert('income_snapshots', {
            'period_start': ps,
            'source_name': s.name,
            'amount': s.amount,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      });
    }
  }

  // ---------------- Spending Snapshots ----------------
  Future<void> saveSpendingSnapshotForPeriod(
    DateTime periodStart,
    List<models.BudgetCategory> categories,
    Map<int, double> spentByCategory,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    await db.transaction((txn) async {
      for (final c in categories) {
        if (c.id == null) continue;
        final spent = (spentByCategory[c.id!] ?? 0.0);
        await txn.insert('spending_snapshots', {
          'period_start': ps,
          'category_id': c.id,
          'category_name': c.name,
          'spent': spent,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<Map<int, double>> getSpendingSnapshotMapFor(
    DateTime periodStart,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    final rows = await db.query(
      'spending_snapshots',
      where: 'period_start = ?',
      whereArgs: [ps],
    );
    return {
      for (final r in rows)
        (r['category_id'] as int): ((r['spent'] as num).toDouble()),
    };
  }

  // ---------------- Liability Snapshots ----------------
  Future<void> saveLiabilitySnapshotForPeriod(
    DateTime periodStart,
    List<models.Liability> liabilities,
    Map<int, double> paidByLiabilityId,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    await db.transaction((txn) async {
      for (final l in liabilities) {
        if (l.id == null) continue;
        await txn.insert('liability_snapshots', {
          'period_start': ps,
          'liability_id': l.id,
          'liability_name': l.name,
          'category_id': l.budgetCategoryId,
          'planned': l.planned,
          'paid': paidByLiabilityId[l.id!] ?? 0.0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<models.LiabilitySnapshot>> getLiabilitySnapshotsFor(
    DateTime periodStart,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    final rows = await db.query(
      'liability_snapshots',
      where: 'period_start = ?',
      whereArgs: [ps],
    );
    return rows.map((m) => models.LiabilitySnapshot.fromMap(m)).toList();
  }

  // ---------------- Fund Snapshots ----------------
  Future<void> saveFundSnapshotForPeriod(
    DateTime periodStart,
    List<models.SinkingFund> funds,
    Map<int, double> contributedByFundId,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    await db.transaction((txn) async {
      for (final f in funds) {
        if (f.id == null) continue;
        await txn.insert('fund_snapshots', {
          'period_start': ps,
          'fund_id': f.id,
          'fund_name': f.name,
          'category_id': f.budgetCategoryId,
          'monthly_contribution': f.monthlyContribution,
          'contributed': contributedByFundId[f.id!] ?? 0.0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<models.FundSnapshot>> getFundSnapshotsFor(
    DateTime periodStart,
  ) async {
    final db = await instance.database;
    final ps = DateTime(
      periodStart.year,
      periodStart.month,
      periodStart.day,
    ).toIso8601String();
    final rows = await db.query(
      'fund_snapshots',
      where: 'period_start = ?',
      whereArgs: [ps],
    );
    return rows.map((m) => models.FundSnapshot.fromMap(m)).toList();
  }

  // ---------------- Bulk Snapshot Loaders ----------------
  DateTime _parseDateOnlyIso(String iso) {
    final dt = DateTime.parse(iso);
    return DateTime(dt.year, dt.month, dt.day);
  }

  Future<Map<DateTime, Map<int, models.BudgetSnapshot>>>
  getAllBudgetSnapshotsGrouped() async {
    final db = await instance.database;
    final rows = await db.query('budget_snapshots');
    final result = <DateTime, Map<int, models.BudgetSnapshot>>{};
    for (final row in rows) {
      final snap = models.BudgetSnapshot.fromMap(row);
      final map = result.putIfAbsent(snap.periodStart, () => {});
      map[snap.categoryId] = snap;
    }
    return result;
  }

  Future<Map<DateTime, double>> getAllIncomeSnapshotSumsGrouped() async {
    final db = await instance.database;
    final rows = await db.rawQuery(
      'SELECT period_start, SUM(amount) as total FROM income_snapshots GROUP BY period_start',
    );
    final result = <DateTime, double>{};
    for (final row in rows) {
      final rawStart = row['period_start'] as String?;
      if (rawStart == null) continue;
      final ps = _parseDateOnlyIso(rawStart);
      result[ps] = ((row['total'] ?? 0) as num).toDouble();
    }
    return result;
  }

  Future<Map<DateTime, Map<int, double>>>
  getAllSpendingSnapshotsGrouped() async {
    final db = await instance.database;
    final rows = await db.query('spending_snapshots');
    final result = <DateTime, Map<int, double>>{};
    for (final row in rows) {
      final rawStart = row['period_start'] as String?;
      if (rawStart == null) continue;
      final ps = _parseDateOnlyIso(rawStart);
      final catId = row['category_id'] as int;
      final spent = ((row['spent'] ?? 0) as num).toDouble();
      final map = result.putIfAbsent(ps, () => {});
      map[catId] = spent;
    }
    return result;
  }

  Future<Map<DateTime, List<models.LiabilitySnapshot>>>
  getAllLiabilitySnapshotsGrouped() async {
    final db = await instance.database;
    final rows = await db.query('liability_snapshots');
    final result = <DateTime, List<models.LiabilitySnapshot>>{};
    for (final row in rows) {
      final snap = models.LiabilitySnapshot.fromMap(row);
      result.putIfAbsent(snap.periodStart, () => []).add(snap);
    }
    return result;
  }

  Future<Map<DateTime, List<models.FundSnapshot>>>
  getAllFundSnapshotsGrouped() async {
    final db = await instance.database;
    final rows = await db.query('fund_snapshots');
    final result = <DateTime, List<models.FundSnapshot>>{};
    for (final row in rows) {
      final snap = models.FundSnapshot.fromMap(row);
      result.putIfAbsent(snap.periodStart, () => []).add(snap);
    }
    return result;
  }
}
