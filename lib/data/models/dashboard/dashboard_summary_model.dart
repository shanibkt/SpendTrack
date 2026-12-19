import 'package:equatable/equatable.dart';

import '../category/category_model.dart';
import '../transaction/transaction_model.dart';

class DailySpendPoint extends Equatable {
  final DateTime date;
  final String label;
  final double expense;
  final double income;

  const DailySpendPoint({
    required this.date,
    required this.label,
    required this.expense,
    required this.income,
  });

  @override
  List<Object?> get props => [date, label, expense, income];
}

class DashboardSummaryModel extends Equatable {
  final String monthKey;
  final double? availableBalance; // null if no account balance info available
  final double monthlyIncome;
  final double monthlyExpense;
  final double previousMonthExpense;
  final double expenseChangePercent;
  final double totalBudgetLimit;
  final List<DailySpendPoint> weeklySeries;
  final List<CategorySpendSummary> categoryBreakdown;
  final List<TransactionModel> recentTransactions;
  final bool autoTrackingActive;
  final bool hasSmsPermission;
  final int detectedSmsTransactions;
  final DateTime? lastScanTime;

  const DashboardSummaryModel({
    required this.monthKey,
    this.availableBalance,
    required this.monthlyIncome,
    required this.monthlyExpense,
    required this.previousMonthExpense,
    required this.expenseChangePercent,
    required this.totalBudgetLimit,
    required this.weeklySeries,
    required this.categoryBreakdown,
    required this.recentTransactions,
    required this.autoTrackingActive,
    required this.hasSmsPermission,
    required this.detectedSmsTransactions,
    this.lastScanTime,
  });

  double get monthlySavings => monthlyIncome - monthlyExpense;

  double get spendingBudgetRatio => totalBudgetLimit > 0
      ? (monthlyExpense / totalBudgetLimit).clamp(0.0, 1.0)
      : (monthlyIncome > 0
            ? (monthlyExpense / monthlyIncome).clamp(0.0, 1.0)
            : 0.0);

  @override
  List<Object?> get props => [
    monthKey,
    availableBalance,
    monthlyIncome,
    monthlyExpense,
    previousMonthExpense,
    expenseChangePercent,
    totalBudgetLimit,
    weeklySeries,
    categoryBreakdown,
    recentTransactions,
    autoTrackingActive,
    hasSmsPermission,
    detectedSmsTransactions,
    lastScanTime,
  ];
}
