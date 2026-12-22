import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../../data/models/budget/budget_model.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/common_methods.dart';
import '../../../util/money_math.dart';
import '../app_database.dart';
import '../local_exception.dart';

class BudgetLocalService {
  Future<MonthlyBudgetOverview> fetchMonthlyBudgetOverview({
    String? monthKey,
  }) async {
    try {
      final db = await AppDatabase().database;
      final targetMonth = monthKey ?? CommonMethods.currentMonthKey();

      final budgetRows = await db.query(
        AppDbConstants.tableBudgets,
        where: '${AppDbConstants.colMonthKey} = ?',
        whereArgs: [targetMonth],
        orderBy: '${AppDbConstants.colLimitAmount} DESC',
      );
      final budgets = budgetRows.map(BudgetModel.fromMap).toList();

      final catRows = await db.query(AppDbConstants.tableCategories);
      final iconByCat = <String, String>{};
      final colorByCat = <String, String>{};
      for (final row in catRows) {
        final name = row[AppDbConstants.colName] as String;
        iconByCat[name] = row[AppDbConstants.colIconCode] as String;
        colorByCat[name] = row[AppDbConstants.colColorHex] as String;
      }

      final spentRows = await db.rawQuery(
        '''
        SELECT
          ${AppDbConstants.colCategoryName} AS cat_name,
          COALESCE(SUM(CASE
            WHEN ${AppDbConstants.colType} = ? THEN ${AppDbConstants.colAmount}
            WHEN ${AppDbConstants.colType} = ? THEN -${AppDbConstants.colAmount}
            ELSE 0
          END), 0) AS total_spent,
          SUM(CASE WHEN ${AppDbConstants.colType} = ? THEN 1 ELSE 0 END) AS tx_count
        FROM ${AppDbConstants.tableTransactions}
        WHERE (${AppDbConstants.colType} = ? OR ${AppDbConstants.colType} = ?)
          AND substr(${AppDbConstants.colTransactionDate}, 1, 7) = ?
        GROUP BY ${AppDbConstants.colCategoryName}
      ''',
        [
          AppConstants.typeExpense,
          AppConstants.typeRefund,
          AppConstants.typeExpense,
          AppConstants.typeExpense,
          AppConstants.typeRefund,
          targetMonth,
        ],
      );

      final spentMap = <String, double>{};
      final countMap = <String, int>{};
      for (final row in spentRows) {
        final catName = row['cat_name'] as String? ?? 'Other';
        spentMap[catName] = MoneyMath.fromPaise(
          math.max(0, MoneyMath.paiseFromDb(row['total_spent'])),
        );
        countMap[catName] = (row['tx_count'] as num?)?.toInt() ?? 0;
      }

      int totalBudgetPaise = 0;
      int totalSpentPaise = 0;
      final items = <BudgetProgressModel>[];

      for (final b in budgets) {
        final spent = spentMap[b.categoryName] ?? 0;
        final cnt = countMap[b.categoryName] ?? 0;
        totalBudgetPaise += MoneyMath.toPaise(b.limitAmount);
        totalSpentPaise += MoneyMath.toPaise(spent);

        items.add(
          BudgetProgressModel(
            budget: b,
            iconKey: iconByCat[b.categoryName] ?? 'other',
            colorHex: colorByCat[b.categoryName] ?? '#4C7DFF',
            spentAmount: spent,
            transactionCount: cnt,
          ),
        );
      }

      // Sort highest utilization first
      items.sort(
        (a, b) => b.utilizationPercent.compareTo(a.utilizationPercent),
      );

      return MonthlyBudgetOverview(
        monthKey: targetMonth,
        totalBudget: MoneyMath.fromPaise(totalBudgetPaise),
        totalSpent: MoneyMath.fromPaise(totalSpentPaise),
        items: items,
      );
    } catch (e) {
      throw LocalException('Unable to load budgets', cause: e);
    }
  }

  Future<void> saveBudget(BudgetModel budget) async {
    try {
      final db = await AppDatabase().database;
      await db.insert(
        AppDbConstants.tableBudgets,
        budget.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      throw LocalException('Unable to save budget', cause: e);
    }
  }

  Future<void> deleteBudget(String id) async {
    try {
      final db = await AppDatabase().database;
      await db.delete(
        AppDbConstants.tableBudgets,
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [id],
      );
    } catch (e) {
      throw LocalException('Unable to delete budget', cause: e);
    }
  }
}
