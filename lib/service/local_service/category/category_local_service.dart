import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../../data/models/category/category_model.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/common_methods.dart';
import '../../../util/money_math.dart';
import '../app_database.dart';
import '../local_exception.dart';

class CategoryLocalService {
  Future<List<CategoryModel>> fetchCategories() async {
    try {
      final db = await AppDatabase().database;
      final rows = await db.query(
        AppDbConstants.tableCategories,
        orderBy:
            '${AppDbConstants.colSortOrder} ASC, ${AppDbConstants.colName} ASC',
      );
      return rows.map(CategoryModel.fromMap).toList();
    } catch (e) {
      throw LocalException('Unable to load categories', cause: e);
    }
  }

  Future<List<CategorySpendSummary>> fetchCategorySummaries({
    String? monthKey,
  }) async {
    try {
      final db = await AppDatabase().database;
      final targetMonth = monthKey ?? CommonMethods.currentMonthKey();
      final categories = await fetchCategories();

      final rows = await db.rawQuery(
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

      final spentByName = <String, double>{};
      final countByName = <String, int>{};
      int totalExpensePaise = 0;

      for (final row in rows) {
        final name = (row['cat_name'] as String?) ?? 'Other';
        final spentPaise = math.max(0, MoneyMath.paiseFromDb(row['total_spent']));
        final spent = MoneyMath.fromPaise(spentPaise);
        final cnt = (row['tx_count'] as num?)?.toInt() ?? 0;
        spentByName[name] = spent;
        countByName[name] = cnt;
        totalExpensePaise += spentPaise;
      }
      final totalExpense = MoneyMath.fromPaise(totalExpensePaise);

      final result = categories.map((cat) {
        final spent = spentByName[cat.name] ?? 0;
        final count = countByName[cat.name] ?? 0;
        final pct = totalExpense > 0 ? (spent / totalExpense) * 100 : 0.0;
        return CategorySpendSummary(
          category: cat,
          spentAmount: spent,
          percentage: pct,
          transactionCount: count,
        );
      }).toList();

      result.sort((a, b) {
        final cmp = b.spentAmount.compareTo(a.spentAmount);
        if (cmp != 0) return cmp;
        return a.category.sortOrder.compareTo(b.category.sortOrder);
      });

      return result;
    } catch (e) {
      throw LocalException(
        'Unable to load category spending summary',
        cause: e,
      );
    }
  }

  Future<String> createCategory(CategoryModel category) async {
    try {
      final db = await AppDatabase().database;
      final map = category.toMap();
      await db.insert(
        AppDbConstants.tableCategories,
        map,
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      return map[AppDbConstants.colId] as String;
    } catch (e) {
      throw LocalException(
        'Category already exists or could not be saved',
        cause: e,
      );
    }
  }

  Future<void> updateCategory({
    required CategoryModel updated,
    required String previousName,
  }) async {
    try {
      final db = await AppDatabase().database;
      await db.transaction((txn) async {
        await txn.update(
          AppDbConstants.tableCategories,
          updated.toMap(),
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [updated.id],
        );

        if (previousName != updated.name) {
          await txn.update(
            AppDbConstants.tableTransactions,
            {AppDbConstants.colCategoryName: updated.name},
            where: '${AppDbConstants.colCategoryName} = ?',
            whereArgs: [previousName],
          );
          await txn.update(
            AppDbConstants.tableBudgets,
            {AppDbConstants.colCategoryName: updated.name},
            where: '${AppDbConstants.colCategoryName} = ?',
            whereArgs: [previousName],
          );
          await txn.update(
            AppDbConstants.tableMerchantRules,
            {AppDbConstants.colCategoryName: updated.name},
            where: '${AppDbConstants.colCategoryName} = ?',
            whereArgs: [previousName],
          );
        }
      });
    } catch (e) {
      throw LocalException('Unable to update category', cause: e);
    }
  }

  Future<void> deleteCategory(CategoryModel category) async {
    if (category.isDefault) {
      throw const LocalException('Default categories cannot be deleted');
    }
    try {
      final db = await AppDatabase().database;
      await db.transaction((txn) async {
        await txn.update(
          AppDbConstants.tableTransactions,
          {AppDbConstants.colCategoryName: 'Other'},
          where: '${AppDbConstants.colCategoryName} = ?',
          whereArgs: [category.name],
        );
        await txn.delete(
          AppDbConstants.tableBudgets,
          where: '${AppDbConstants.colCategoryName} = ?',
          whereArgs: [category.name],
        );
        await txn.delete(
          AppDbConstants.tableMerchantRules,
          where: '${AppDbConstants.colCategoryName} = ?',
          whereArgs: [category.name],
        );
        await txn.delete(
          AppDbConstants.tableCategories,
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [category.id],
        );
      });
    } catch (e) {
      throw LocalException('Unable to delete category', cause: e);
    }
  }
}
