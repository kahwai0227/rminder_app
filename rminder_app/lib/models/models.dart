class SinkingFund {
  final int? id;
  final String name;
  final double targetAmount;
  final double balance;
  final double monthlyContribution;
  final int? budgetCategoryId; // optional: link to a category for contributions

  const SinkingFund({
    this.id,
    required this.name,
    required this.targetAmount,
    required this.balance,
    required this.monthlyContribution,
    this.budgetCategoryId,
  });

  SinkingFund copyWith({
    int? id,
    String? name,
    double? targetAmount,
    double? balance,
    double? monthlyContribution,
    int? budgetCategoryId,
    bool clearBudgetCategoryId = false,
  }) {
    return SinkingFund(
      id: id ?? this.id,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      balance: balance ?? this.balance,
      monthlyContribution: monthlyContribution ?? this.monthlyContribution,
      budgetCategoryId: clearBudgetCategoryId
          ? null
          : (budgetCategoryId ?? this.budgetCategoryId),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'target_amount': targetAmount,
      'balance': balance,
      'monthly_contribution': monthlyContribution,
      'budgetCategoryId': budgetCategoryId,
    };
  }

  factory SinkingFund.fromMap(Map<String, dynamic> map) {
    return SinkingFund(
      id: map['id'] as int?,
      name: map['name'] as String,
      targetAmount: ((map['target_amount'] ?? 0) as num).toDouble(),
      balance: ((map['balance'] ?? 0) as num).toDouble(),
      monthlyContribution: ((map['monthly_contribution'] ?? 0) as num)
          .toDouble(),
      budgetCategoryId: map['budgetCategoryId'] as int?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SinkingFund &&
        other.id == id &&
        other.name == name &&
        other.targetAmount == targetAmount &&
        other.balance == balance &&
        other.monthlyContribution == monthlyContribution &&
        other.budgetCategoryId == budgetCategoryId;
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    targetAmount,
    balance,
    monthlyContribution,
    budgetCategoryId,
  );
}

class BudgetCategory {
  final int? id;
  final String name;
  final double budgetLimit;
  final double spent;
  final bool inBudget;

  const BudgetCategory({
    this.id,
    required this.name,
    required this.budgetLimit,
    required this.spent,
    this.inBudget = true,
  });

  BudgetCategory copyWith({
    int? id,
    String? name,
    double? budgetLimit,
    double? spent,
    bool? inBudget,
  }) {
    return BudgetCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      budgetLimit: budgetLimit ?? this.budgetLimit,
      spent: spent ?? this.spent,
      inBudget: inBudget ?? this.inBudget,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'budget_limit': budgetLimit,
      'spent': spent,
      'in_budget': inBudget ? 1 : 0,
    };
  }

  factory BudgetCategory.fromMap(Map<String, dynamic> map) {
    return BudgetCategory(
      id: map['id'] as int?,
      name: map['name'] as String,
      budgetLimit: ((map['budget_limit'] ?? 0) as num).toDouble(),
      spent: ((map['spent'] ?? 0) as num).toDouble(),
      inBudget: ((map['in_budget'] ?? 1) as num).toInt() == 1,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BudgetCategory &&
        other.id == id &&
        other.name == name &&
        other.budgetLimit == budgetLimit &&
        other.spent == spent &&
        other.inBudget == inBudget;
  }

  @override
  int get hashCode => Object.hash(id, name, budgetLimit, spent, inBudget);
}

class Transaction {
  final int? id;
  final int categoryId;
  final double amount;
  final DateTime date;
  final String? note;

  const Transaction({
    this.id,
    required this.categoryId,
    required this.amount,
    required this.date,
    this.note,
  });

  Transaction copyWith({
    int? id,
    int? categoryId,
    double? amount,
    DateTime? date,
    String? note,
    bool clearNote = false,
  }) {
    return Transaction(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      note: clearNote ? null : (note ?? this.note),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'categoryId': categoryId,
      'amount': amount,
      'date': date.toIso8601String(),
      'note': note,
    };
  }

  factory Transaction.fromMap(Map<String, dynamic> map) {
    return Transaction(
      id: map['id'] as int?,
      categoryId: map['categoryId'] as int,
      amount: ((map['amount'] ?? 0) as num).toDouble(),
      date: DateTime.parse(map['date'] as String),
      note: map['note'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Transaction &&
        other.id == id &&
        other.categoryId == categoryId &&
        other.amount == amount &&
        other.date == date &&
        other.note == note;
  }

  @override
  int get hashCode => Object.hash(id, categoryId, amount, date, note);
}

class IncomeSource {
  final int? id;
  final String name;
  final double amount;

  const IncomeSource({this.id, required this.name, required this.amount});

  IncomeSource copyWith({int? id, String? name, double? amount}) {
    return IncomeSource(
      id: id ?? this.id,
      name: name ?? this.name,
      amount: amount ?? this.amount,
    );
  }

  Map<String, dynamic> toMap() {
    return {'id': id, 'name': name, 'amount': amount};
  }

  factory IncomeSource.fromMap(Map<String, dynamic> map) {
    return IncomeSource(
      id: map['id'] as int?,
      name: map['name'] as String,
      amount: ((map['amount'] ?? 0) as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is IncomeSource &&
        other.id == id &&
        other.name == name &&
        other.amount == amount;
  }

  @override
  int get hashCode => Object.hash(id, name, amount);
}

class Liability {
  final int? id;
  final String name;
  final double balance;
  final double planned; // planned monthly payment
  final int budgetCategoryId; // links to a BudgetCategory used for payments
  final bool isArchived; // true when paid off and hidden from active period

  const Liability({
    this.id,
    required this.name,
    required this.balance,
    required this.planned,
    required this.budgetCategoryId,
    this.isArchived = false,
  });

  Liability copyWith({
    int? id,
    String? name,
    double? balance,
    double? planned,
    int? budgetCategoryId,
    bool? isArchived,
  }) {
    return Liability(
      id: id ?? this.id,
      name: name ?? this.name,
      balance: balance ?? this.balance,
      planned: planned ?? this.planned,
      budgetCategoryId: budgetCategoryId ?? this.budgetCategoryId,
      isArchived: isArchived ?? this.isArchived,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'balance': balance,
      'planned': planned,
      'budgetCategoryId': budgetCategoryId,
      'is_archived': isArchived ? 1 : 0,
    };
  }

  factory Liability.fromMap(Map<String, dynamic> map) {
    return Liability(
      id: map['id'] as int?,
      name: map['name'] as String,
      balance: ((map['balance'] ?? 0) as num).toDouble(),
      planned: ((map['planned'] ?? 0) as num).toDouble(),
      budgetCategoryId: map['budgetCategoryId'] as int,
      isArchived: ((map['is_archived'] ?? 0) as num).toInt() == 1,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Liability &&
        other.id == id &&
        other.name == name &&
        other.balance == balance &&
        other.planned == planned &&
        other.budgetCategoryId == budgetCategoryId &&
        other.isArchived == isArchived;
  }

  @override
  int get hashCode =>
      Object.hash(id, name, balance, planned, budgetCategoryId, isArchived);
}

class BudgetSnapshot {
  final int? id;
  final DateTime periodStart; // date-only anchor for the period
  final int categoryId;
  final String categoryName; // name at time of snapshot (for stability)
  final double budgetLimit;

  const BudgetSnapshot({
    this.id,
    required this.periodStart,
    required this.categoryId,
    required this.categoryName,
    required this.budgetLimit,
  });

  BudgetSnapshot copyWith({
    int? id,
    DateTime? periodStart,
    int? categoryId,
    String? categoryName,
    double? budgetLimit,
  }) {
    return BudgetSnapshot(
      id: id ?? this.id,
      periodStart: periodStart ?? this.periodStart,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      budgetLimit: budgetLimit ?? this.budgetLimit,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'period_start': DateTime(
        periodStart.year,
        periodStart.month,
        periodStart.day,
      ).toIso8601String(),
      'category_id': categoryId,
      'category_name': categoryName,
      'budget_limit': budgetLimit,
    };
  }

  factory BudgetSnapshot.fromMap(Map<String, dynamic> map) {
    final ps = DateTime.parse(map['period_start'] as String);
    final p = DateTime(ps.year, ps.month, ps.day);
    return BudgetSnapshot(
      id: map['id'] as int?,
      periodStart: p,
      categoryId: map['category_id'] as int,
      categoryName: map['category_name'] as String,
      budgetLimit: ((map['budget_limit'] ?? 0) as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BudgetSnapshot &&
        other.id == id &&
        other.periodStart == periodStart &&
        other.categoryId == categoryId &&
        other.categoryName == categoryName &&
        other.budgetLimit == budgetLimit;
  }

  @override
  int get hashCode =>
      Object.hash(id, periodStart, categoryId, categoryName, budgetLimit);
}

class SpendingSnapshot {
  final int? id;
  final DateTime periodStart;
  final int categoryId;
  final String categoryName;
  final double spent; // positive spend captured at close

  const SpendingSnapshot({
    this.id,
    required this.periodStart,
    required this.categoryId,
    required this.categoryName,
    required this.spent,
  });

  SpendingSnapshot copyWith({
    int? id,
    DateTime? periodStart,
    int? categoryId,
    String? categoryName,
    double? spent,
  }) {
    return SpendingSnapshot(
      id: id ?? this.id,
      periodStart: periodStart ?? this.periodStart,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      spent: spent ?? this.spent,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'period_start': DateTime(
        periodStart.year,
        periodStart.month,
        periodStart.day,
      ).toIso8601String(),
      'category_id': categoryId,
      'category_name': categoryName,
      'spent': spent,
    };
  }

  factory SpendingSnapshot.fromMap(Map<String, dynamic> map) {
    final ps = DateTime.parse(map['period_start'] as String);
    final p = DateTime(ps.year, ps.month, ps.day);
    return SpendingSnapshot(
      id: map['id'] as int?,
      periodStart: p,
      categoryId: map['category_id'] as int,
      categoryName: map['category_name'] as String,
      spent: ((map['spent'] ?? 0) as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SpendingSnapshot &&
        other.id == id &&
        other.periodStart == periodStart &&
        other.categoryId == categoryId &&
        other.categoryName == categoryName &&
        other.spent == spent;
  }

  @override
  int get hashCode =>
      Object.hash(id, periodStart, categoryId, categoryName, spent);
}

class LiabilitySnapshot {
  final int? id;
  final DateTime periodStart;
  final int liabilityId;
  final String liabilityName;
  final int categoryId; // category used for payments at the time
  final double planned;
  final double paid; // total payments recorded in the period

  const LiabilitySnapshot({
    this.id,
    required this.periodStart,
    required this.liabilityId,
    required this.liabilityName,
    required this.categoryId,
    required this.planned,
    required this.paid,
  });

  LiabilitySnapshot copyWith({
    int? id,
    DateTime? periodStart,
    int? liabilityId,
    String? liabilityName,
    int? categoryId,
    double? planned,
    double? paid,
  }) {
    return LiabilitySnapshot(
      id: id ?? this.id,
      periodStart: periodStart ?? this.periodStart,
      liabilityId: liabilityId ?? this.liabilityId,
      liabilityName: liabilityName ?? this.liabilityName,
      categoryId: categoryId ?? this.categoryId,
      planned: planned ?? this.planned,
      paid: paid ?? this.paid,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'period_start': DateTime(
        periodStart.year,
        periodStart.month,
        periodStart.day,
      ).toIso8601String(),
      'liability_id': liabilityId,
      'liability_name': liabilityName,
      'category_id': categoryId,
      'planned': planned,
      'paid': paid,
    };
  }

  factory LiabilitySnapshot.fromMap(Map<String, dynamic> map) {
    final ps = DateTime.parse(map['period_start'] as String);
    final p = DateTime(ps.year, ps.month, ps.day);
    return LiabilitySnapshot(
      id: map['id'] as int?,
      periodStart: p,
      liabilityId: map['liability_id'] as int,
      liabilityName: map['liability_name'] as String,
      categoryId: map['category_id'] as int,
      planned: ((map['planned'] ?? 0) as num).toDouble(),
      paid: ((map['paid'] ?? 0) as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LiabilitySnapshot &&
        other.id == id &&
        other.periodStart == periodStart &&
        other.liabilityId == liabilityId &&
        other.liabilityName == liabilityName &&
        other.categoryId == categoryId &&
        other.planned == planned &&
        other.paid == paid;
  }

  @override
  int get hashCode => Object.hash(
    id,
    periodStart,
    liabilityId,
    liabilityName,
    categoryId,
    planned,
    paid,
  );
}

class FundSnapshot {
  final int? id;
  final DateTime periodStart;
  final int fundId;
  final String fundName;
  final int? categoryId; // category used for contributions at the time (optional)
  final double monthlyContribution;
  final double contributed; // total contributions recorded in the period

  const FundSnapshot({
    this.id,
    required this.periodStart,
    required this.fundId,
    required this.fundName,
    required this.categoryId,
    required this.monthlyContribution,
    required this.contributed,
  });

  FundSnapshot copyWith({
    int? id,
    DateTime? periodStart,
    int? fundId,
    String? fundName,
    int? categoryId,
    bool clearCategoryId = false,
    double? monthlyContribution,
    double? contributed,
  }) {
    return FundSnapshot(
      id: id ?? this.id,
      periodStart: periodStart ?? this.periodStart,
      fundId: fundId ?? this.fundId,
      fundName: fundName ?? this.fundName,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      monthlyContribution: monthlyContribution ?? this.monthlyContribution,
      contributed: contributed ?? this.contributed,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'period_start': DateTime(
        periodStart.year,
        periodStart.month,
        periodStart.day,
      ).toIso8601String(),
      'fund_id': fundId,
      'fund_name': fundName,
      'category_id': categoryId,
      'monthly_contribution': monthlyContribution,
      'contributed': contributed,
    };
  }

  factory FundSnapshot.fromMap(Map<String, dynamic> map) {
    final ps = DateTime.parse(map['period_start'] as String);
    final p = DateTime(ps.year, ps.month, ps.day);
    return FundSnapshot(
      id: map['id'] as int?,
      periodStart: p,
      fundId: map['fund_id'] as int,
      fundName: map['fund_name'] as String,
      categoryId: map['category_id'] as int?,
      monthlyContribution: ((map['monthly_contribution'] ?? 0) as num)
          .toDouble(),
      contributed: ((map['contributed'] ?? 0) as num).toDouble(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FundSnapshot &&
        other.id == id &&
        other.periodStart == periodStart &&
        other.fundId == fundId &&
        other.fundName == fundName &&
        other.categoryId == categoryId &&
        other.monthlyContribution == monthlyContribution &&
        other.contributed == contributed;
  }

  @override
  int get hashCode => Object.hash(
    id,
    periodStart,
    fundId,
    fundName,
    categoryId,
    monthlyContribution,
    contributed,
  );
}
