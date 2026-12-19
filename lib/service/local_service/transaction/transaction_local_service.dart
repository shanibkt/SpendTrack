import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';

import '../../../data/models/transaction/transaction_model.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/money_math.dart';
import '../app_database.dart';
import '../local_exception.dart';

class TransactionLocalService {
  Future<TransactionListBundle> fetchTransactions({
    TransactionFilter filter = const TransactionFilter(),
    int page = 1,
    int perPage = AppConstants.defaultPageSize,
  }) async {
    try {
      final db = await AppDatabase().database;
      final where = <String>[];
      final args = <Object?>[];

      final search = filter.search.trim();
      if (search.isNotEmpty) {
        where.add(
          '(${AppDbConstants.colMerchant} LIKE ? OR '
          '${AppDbConstants.colCategoryName} LIKE ? OR '
          'COALESCE(${AppDbConstants.colDescription}, \'\') LIKE ? OR '
          'COALESCE(${AppDbConstants.colNotes}, \'\') LIKE ?)',
        );
        final pattern = '%$search%';
        args.addAll([pattern, pattern, pattern, pattern]);
      }

      if (filter.type != 'all') {
        where.add('${AppDbConstants.colType} = ?');
        args.add(filter.type);
      }

      if (filter.categoryName != 'All' && filter.categoryName.isNotEmpty) {
        where.add('${AppDbConstants.colCategoryName} = ?');
        args.add(filter.categoryName);
      }

      if (filter.accountMask != 'All' && filter.accountMask.isNotEmpty) {
        where.add('${AppDbConstants.colAccountMask} = ?');
        args.add(filter.accountMask);
      }

      if (filter.detectionSource != 'all') {
        where.add('${AppDbConstants.colDetectionSource} = ?');
        args.add(filter.detectionSource);
      }

      if (filter.startDate != null) {
        final start = DateTime(
          filter.startDate!.year,
          filter.startDate!.month,
          filter.startDate!.day,
        );
        where.add('${AppDbConstants.colTransactionDate} >= ?');
        args.add(start.toIso8601String());
      }

      if (filter.endDate != null) {
        final end = DateTime(
          filter.endDate!.year,
          filter.endDate!.month,
          filter.endDate!.day,
          23,
          59,
          59,
        );
        where.add('${AppDbConstants.colTransactionDate} <= ?');
        args.add(end.toIso8601String());
      }

      final whereClause = where.isEmpty ? null : where.join(' AND ');

      final rows = await db.query(
        AppDbConstants.tableTransactions,
        where: whereClause,
        whereArgs: args.isEmpty ? null : args,
        orderBy:
            '${AppDbConstants.colTransactionDate} DESC, ${AppDbConstants.colId} DESC',
        limit: perPage + 1,
        offset: (page - 1) * perPage,
      );

      final hasMore = rows.length > perPage;
      final pageRows = hasMore ? rows.sublist(0, perPage) : rows;
      final transactions = pageRows.map(TransactionModel.fromMap).toList();

      // Totals across matching filter
      final totalsRows = await db.rawQuery('''
        SELECT
          ${AppDbConstants.colType} AS tx_type,
          COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS sum_amount
        FROM ${AppDbConstants.tableTransactions}
        ${whereClause != null ? 'WHERE $whereClause' : ''}
        GROUP BY ${AppDbConstants.colType}
      ''', args);

      int totalIncomePaise = 0;
      int totalExpensePaise = 0;
      int totalRefundPaise = 0;
      for (final row in totalsRows) {
        final t = row['tx_type'] as String? ?? '';
        final p = MoneyMath.toPaise(
          (row['sum_amount'] as num?)?.toDouble() ?? 0,
        );
        if (t == AppConstants.typeIncome) {
          totalIncomePaise += p;
        } else if (t == AppConstants.typeExpense) {
          totalExpensePaise += p;
        } else if (t == AppConstants.typeRefund) {
          totalRefundPaise += p;
        }
      }
      final totalIncome = MoneyMath.fromPaise(totalIncomePaise);
      final totalExpense = filter.type == AppConstants.typeRefund
          ? MoneyMath.fromPaise(totalRefundPaise)
          : MoneyMath.fromPaise(
              math.max(0, totalExpensePaise - totalRefundPaise),
            );

      final accountRows = await db.rawQuery('''
        SELECT DISTINCT ${AppDbConstants.colAccountMask} AS acc
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colAccountMask} IS NOT NULL
          AND ${AppDbConstants.colAccountMask} != ''
        ORDER BY acc ASC
      ''');

      final accounts = accountRows
          .map((r) => r['acc'] as String?)
          .whereType<String>()
          .toList();

      return TransactionListBundle(
        transactions: transactions,
        totalIncome: totalIncome,
        totalExpense: totalExpense,
        availableAccounts: accounts,
        hasMore: hasMore,
      );
    } catch (e) {
      throw LocalException('Unable to load transactions', cause: e);
    }
  }

  Future<TransactionModel?> fetchTransactionById(int id) async {
    try {
      final db = await AppDatabase().database;
      final rows = await db.query(
        AppDbConstants.tableTransactions,
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return TransactionModel.fromMap(rows.first);
    } catch (e) {
      throw LocalException('Unable to load transaction details', cause: e);
    }
  }

  Future<int> insertTransaction(TransactionModel tx) async {
    try {
      final db = await AppDatabase().database;
      return await db.insert(AppDbConstants.tableTransactions, tx.toMap());
    } catch (e) {
      throw LocalException('Unable to save transaction', cause: e);
    }
  }

  Future<void> updateTransaction(TransactionModel tx) async {
    try {
      final db = await AppDatabase().database;
      await db.transaction((txn) async {
        await txn.update(
          AppDbConstants.tableTransactions,
          tx.copyWith(updatedAt: DateTime.now()).toMap(),
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [tx.id],
        );

        final pattern = tx.merchant.trim().toLowerCase();
        if (pattern.isNotEmpty) {
          await txn.insert(AppDbConstants.tableMerchantRules, {
            AppDbConstants.colMerchantPattern: pattern,
            AppDbConstants.colCategoryName: tx.categoryName,
            AppDbConstants.colUpdatedAt: DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });
    } catch (e) {
      throw LocalException('Unable to update transaction', cause: e);
    }
  }

  Future<void> deleteTransaction(int id) async {
    try {
      final db = await AppDatabase().database;
      await db.delete(
        AppDbConstants.tableTransactions,
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [id],
      );
    } catch (e) {
      throw LocalException('Unable to delete transaction', cause: e);
    }
  }

  Future<void> reportParseIssue({
    required int transactionId,
    required String issueType,
    String? comment,
  }) async {
    try {
      final db = await AppDatabase().database;
      await db.transaction((txn) async {
        await txn.insert(AppDbConstants.tableParseReports, {
          AppDbConstants.colTransactionId: transactionId,
          AppDbConstants.colIssueType: issueType,
          AppDbConstants.colComment: comment,
          AppDbConstants.colCreatedAt: DateTime.now().toIso8601String(),
        });
        await txn.update(
          AppDbConstants.tableTransactions,
          {
            AppDbConstants.colIsReported: 1,
            AppDbConstants.colUpdatedAt: DateTime.now().toIso8601String(),
          },
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [transactionId],
        );
      });
    } catch (e) {
      throw LocalException('Unable to submit parse feedback', cause: e);
    }
  }
}
