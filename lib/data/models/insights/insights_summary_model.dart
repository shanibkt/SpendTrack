import 'package:equatable/equatable.dart';

import '../category/category_model.dart';
import '../dashboard/dashboard_summary_model.dart';

enum InsightsPeriod { daily, weekly, monthly, yearly }

class MerchantSpendItem extends Equatable {
  final String merchant;
  final String categoryName;
  final String iconKey;
  final String colorHex;
  final double totalAmount;
  final int transactionCount;

  const MerchantSpendItem({
    required this.merchant,
    required this.categoryName,
    required this.iconKey,
    required this.colorHex,
    required this.totalAmount,
    required this.transactionCount,
  });

  @override
  List<Object?> get props => [
    merchant,
    categoryName,
    iconKey,
    colorHex,
    totalAmount,
    transactionCount,
  ];
}

class DaySpendItem extends Equatable {
  final DateTime date;
  final double totalAmount;
  final int transactionCount;

  const DaySpendItem({
    required this.date,
    required this.totalAmount,
    required this.transactionCount,
  });

  @override
  List<Object?> get props => [date, totalAmount, transactionCount];
}

class InsightsSummaryModel extends Equatable {
  final InsightsPeriod period;
  final double dailyExpenses;
  final double weeklyExpenses;
  final double monthlyExpenses;
  final double yearlyExpenses;
  final double periodIncome;
  final double periodExpenses;
  final double averageDailySpend;
  final double monthlySavingsRate;
  final List<DailySpendPoint> trendSeries;
  final List<CategorySpendSummary> categoryBreakdown;
  final List<MerchantSpendItem> topMerchants;
  final List<DaySpendItem> highestSpendingDays;

  const InsightsSummaryModel({
    required this.period,
    required this.dailyExpenses,
    required this.weeklyExpenses,
    required this.monthlyExpenses,
    required this.yearlyExpenses,
    required this.periodIncome,
    required this.periodExpenses,
    required this.averageDailySpend,
    required this.monthlySavingsRate,
    required this.trendSeries,
    required this.categoryBreakdown,
    required this.topMerchants,
    required this.highestSpendingDays,
  });

  @override
  List<Object?> get props => [
    period,
    dailyExpenses,
    weeklyExpenses,
    monthlyExpenses,
    yearlyExpenses,
    periodIncome,
    periodExpenses,
    averageDailySpend,
    monthlySavingsRate,
    trendSeries,
    categoryBreakdown,
    topMerchants,
    highestSpendingDays,
  ];
}
