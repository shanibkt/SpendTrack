import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

import '../../../util/app_db_constants.dart';
import '../../../util/money_math.dart';

class BudgetModel extends Equatable {
  final String? id;
  final String? categoryId;
  final String categoryName;
  final double limitAmount;
  final String monthKey;
  final double alertThreshold;
  final DateTime createdAt;

  const BudgetModel({
    this.id,
    this.categoryId,
    required this.categoryName,
    required this.limitAmount,
    required this.monthKey,
    this.alertThreshold = 0.8,
    required this.createdAt,
  });

  factory BudgetModel.fromMap(Map<String, Object?> map) => BudgetModel(
    id: map[AppDbConstants.colId]?.toString(),
    categoryId: map[AppDbConstants.colCategoryId]?.toString(),
    categoryName: (map[AppDbConstants.colCategoryName] as String?) ?? 'Other',
    limitAmount: MoneyMath.fromDbPaise(map[AppDbConstants.colLimitAmount]),
    monthKey: (map[AppDbConstants.colMonthKey] as String?) ?? '',
    alertThreshold:
        (map[AppDbConstants.colAlertThreshold] as num?)?.toDouble() ?? 0.8,
    createdAt:
        DateTime.tryParse(map[AppDbConstants.colCreatedAt]?.toString() ?? '') ??
        DateTime.now(),
  );

  Map<String, Object?> toMap() => {
    AppDbConstants.colId: id ?? const Uuid().v4(),
    AppDbConstants.colCategoryId: categoryId,
    AppDbConstants.colCategoryName: categoryName,
    AppDbConstants.colLimitAmount: MoneyMath.toPaise(limitAmount),
    AppDbConstants.colMonthKey: monthKey,
    AppDbConstants.colAlertThreshold: alertThreshold,
    AppDbConstants.colCreatedAt: createdAt.toIso8601String(),
  };

  BudgetModel copyWith({
    String? id,
    String? categoryId,
    String? categoryName,
    double? limitAmount,
    String? monthKey,
    double? alertThreshold,
    DateTime? createdAt,
  }) {
    return BudgetModel(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      limitAmount: limitAmount ?? this.limitAmount,
      monthKey: monthKey ?? this.monthKey,
      alertThreshold: alertThreshold ?? this.alertThreshold,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    categoryId,
    categoryName,
    limitAmount,
    monthKey,
    alertThreshold,
    createdAt,
  ];
}

class BudgetProgressModel extends Equatable {
  final BudgetModel budget;
  final String iconKey;
  final String colorHex;
  final double spentAmount;
  final int transactionCount;

  const BudgetProgressModel({
    required this.budget,
    required this.iconKey,
    required this.colorHex,
    required this.spentAmount,
    this.transactionCount = 0,
  });

  double get remainingAmount => budget.limitAmount - spentAmount;

  double get utilizationRatio => budget.limitAmount > 0
      ? (spentAmount / budget.limitAmount).clamp(0.0, 1.5)
      : 0.0;

  double get utilizationPercent =>
      budget.limitAmount > 0 ? (spentAmount / budget.limitAmount) * 100 : 0.0;

  bool get isOverBudget => spentAmount > budget.limitAmount;

  bool get isNearLimit =>
      !isOverBudget &&
      budget.limitAmount > 0 &&
      (spentAmount / budget.limitAmount) >= budget.alertThreshold;

  @override
  List<Object?> get props => [
    budget,
    iconKey,
    colorHex,
    spentAmount,
    transactionCount,
  ];
}

class MonthlyBudgetOverview extends Equatable {
  final String monthKey;
  final double totalBudget;
  final double totalSpent;
  final List<BudgetProgressModel> items;

  const MonthlyBudgetOverview({
    required this.monthKey,
    required this.totalBudget,
    required this.totalSpent,
    required this.items,
  });

  double get remainingAmount => totalBudget - totalSpent;

  double get overallRatio =>
      totalBudget > 0 ? (totalSpent / totalBudget).clamp(0.0, 1.0) : 0.0;

  int get alertCount =>
      items.where((b) => b.isOverBudget || b.isNearLimit).length;

  @override
  List<Object?> get props => [monthKey, totalBudget, totalSpent, items];
}
