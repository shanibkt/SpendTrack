import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/dashboard/dashboard_summary_model.dart';
import '../../../data/models/transaction/transaction_model.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/app_sp.dart';
import '../../../util/common_methods.dart';
import '../../../util/money_math.dart';
import '../app_database.dart';
import '../local_exception.dart';

class DashboardLocalService {
  Future<DashboardSummaryModel> fetchDashboardSummary({
    required String monthKey,
  }) async {
    try {
      final db = await AppDatabase().database;
      final prevMonthKey = CommonMethods.previousMonthKey(monthKey);
      
      final currentMonthStart = '$monthKey-01';
      final currentMonthEnd = _getNextMonthFirstDay(monthKey);
      
      final prevMonthStart = '$prevMonthKey-01';
      final prevMonthEnd = _getNextMonthFirstDay(prevMonthKey);

      // Monthly totals for selected month
      final monthRows = await db.rawQuery(
        '''
        SELECT
          ${AppDbConstants.colType} AS tx_type,
          COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS total_amount
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colTransactionDate} >= ? AND ${AppDbConstants.colTransactionDate} < ?
        GROUP BY ${AppDbConstants.colType}
      ''',
        [currentMonthStart, currentMonthEnd],
      );

      int monthlyIncomePaise = 0;
      int monthlyExpensePaise = 0;
      int monthlyRefundPaise = 0;
      for (final r in monthRows) {
        final t = r['tx_type'] as String? ?? '';
        final p = MoneyMath.paiseFromDb(r['total_amount']);
        if (t == AppConstants.typeIncome) {
          monthlyIncomePaise += p;
        } else if (t == AppConstants.typeExpense) {
          monthlyExpensePaise += p;
        } else if (t == AppConstants.typeRefund) {
          monthlyRefundPaise += p;
        }
      }
      final monthlyIncome = MoneyMath.fromPaise(monthlyIncomePaise);
      final monthlyExpense = MoneyMath.fromPaise(
        math.max(0, monthlyExpensePaise - monthlyRefundPaise),
      );

      // Previous month net expense (expenses minus refunds) for MoM delta
      final prevRows = await db.rawQuery(
        '''
        SELECT
          ${AppDbConstants.colType} AS tx_type,
          COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS prev_val
        FROM ${AppDbConstants.tableTransactions}
        WHERE (${AppDbConstants.colType} = ? OR ${AppDbConstants.colType} = ?)
          AND ${AppDbConstants.colTransactionDate} >= ? AND ${AppDbConstants.colTransactionDate} < ?
        GROUP BY ${AppDbConstants.colType}
      ''',
        [AppConstants.typeExpense, AppConstants.typeRefund, prevMonthStart, prevMonthEnd],
      );

      int prevExpPaise = 0;
      int prevRefPaise = 0;
      for (final r in prevRows) {
        final t = r['tx_type'] as String? ?? '';
        final p = MoneyMath.paiseFromDb(r['prev_val']);
        if (t == AppConstants.typeExpense) prevExpPaise += p;
        if (t == AppConstants.typeRefund) prevRefPaise += p;
      }
      final prevExpense = MoneyMath.fromPaise(
        math.max(0, prevExpPaise - prevRefPaise),
      );
      final changePct = prevExpense > 0
          ? ((monthlyExpense - prevExpense) / prevExpense) * 100
          : 0.0;

      // Available balance only when supported bank account data exists & user enabled it
      double? availableBalance;
      if (AppSp.showBalanceCard) {
        final realAccRows = await db.rawQuery('''
          SELECT
            COUNT(*) AS cnt,
            COALESCE(SUM(${AppDbConstants.colLatestBalance}), 0) AS total_bal
          FROM ${AppDbConstants.tableAccounts}
        ''');
        final realAccCount = (realAccRows.first['cnt'] as num?)?.toInt() ?? 0;
        if (realAccCount > 0) {
          availableBalance = MoneyMath.fromDbPaise(
              realAccRows.first['total_bal']);
        } else {
          final acctCountRows = await db.rawQuery('''
            SELECT COUNT(*) AS cnt
            FROM ${AppDbConstants.tableTransactions}
            WHERE ${AppDbConstants.colAccountMask} IS NOT NULL
              AND ${AppDbConstants.colAccountMask} != ''
          ''');
          final hasBankAccount =
              ((acctCountRows.first['cnt'] as num?)?.toInt() ?? 0) > 0;
          if (hasBankAccount) {
            final netRows = await db.rawQuery('''
              SELECT
                ${AppDbConstants.colType} AS tx_type,
                COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS sum_val
              FROM ${AppDbConstants.tableTransactions}
              GROUP BY ${AppDbConstants.colType}
            ''');
            int allInPaise = 0;
            int allOutPaise = 0;
            for (final r in netRows) {
              final t = r['tx_type'] as String? ?? '';
              final v = MoneyMath.paiseFromDb(r['sum_val']);
              if (t == AppConstants.typeIncome ||
                  t == AppConstants.typeRefund) {
                allInPaise += v;
              } else if (t == AppConstants.typeExpense) {
                allOutPaise += v;
              }
            }
            availableBalance = MoneyMath.fromPaise(math.max(0, allInPaise - allOutPaise));
          }
        }
      }

      // Total budget limit for selected month
      final budgetSumRows = await db.rawQuery(
        '''
        SELECT COALESCE(SUM(${AppDbConstants.colLimitAmount}), 0) AS total_budget
        FROM ${AppDbConstants.tableBudgets}
        WHERE ${AppDbConstants.colMonthKey} = ?
      ''',
        [monthKey],
      );
      final totalBudgetLimit = MoneyMath.fromDbPaise(
          budgetSumRows.first['total_budget']);

      // Weekly 7-day series ending today (or end of selected month)
      final now = DateTime.now();
      final isCurrentMonth = monthKey == CommonMethods.currentMonthKey(now);
      final anchorDate = isCurrentMonth
          ? DateTime(now.year, now.month, now.day)
          : _endOfMonth(monthKey);

      final weeklySeries = <DailySpendPoint>[];
      for (int offset = 6; offset >= 0; offset--) {
        final day = DateTime(anchorDate.year, anchorDate.month, anchorDate.day - offset);
        final nextDay = DateTime(day.year, day.month, day.day + 1);
        final dayPrefix = DateFormat('yyyy-MM-dd').format(day);
        final nextDayPrefix = DateFormat('yyyy-MM-dd').format(nextDay);
        
        final dayRows = await db.rawQuery(
          '''
          SELECT
            ${AppDbConstants.colType} AS tx_type,
            COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS val
          FROM ${AppDbConstants.tableTransactions}
          WHERE ${AppDbConstants.colTransactionDate} >= ? AND ${AppDbConstants.colTransactionDate} < ?
          GROUP BY ${AppDbConstants.colType}
        ''',
          [dayPrefix, nextDayPrefix],
        );

        int dayExpPaise = 0;
        int dayRefPaise = 0;
        int dayIncPaise = 0;
        for (final r in dayRows) {
          final t = r['tx_type'] as String? ?? '';
          final p = MoneyMath.paiseFromDb(r['val']);
          if (t == AppConstants.typeExpense) dayExpPaise += p;
          if (t == AppConstants.typeRefund) dayRefPaise += p;
          if (t == AppConstants.typeIncome) dayIncPaise += p;
        }
        weeklySeries.add(
          DailySpendPoint(
            date: day,
            label: DateFormat('E').format(day).substring(0, 3),
            expense: MoneyMath.fromPaise(
              math.max(0, dayExpPaise - dayRefPaise),
            ),
            income: MoneyMath.fromPaise(dayIncPaise),
          ),
        );
      }

      // Category breakdown for donut chart (net of refunds)
      final catRows = await db.query(AppDbConstants.tableCategories);
      final catByName = {
        for (final row in catRows)
          (row[AppDbConstants.colName] as String): CategoryModel.fromMap(row),
      };

      final catAggRows = await db.rawQuery(
        '''
        SELECT
          ${AppDbConstants.colCategoryName} AS cat_name,
          COALESCE(SUM(CASE
            WHEN ${AppDbConstants.colType} = ? THEN ${AppDbConstants.colAmount}
            WHEN ${AppDbConstants.colType} = ? THEN -${AppDbConstants.colAmount}
            ELSE 0
          END), 0) AS net_spent,
          SUM(CASE WHEN ${AppDbConstants.colType} = ? THEN 1 ELSE 0 END) AS tx_count
        FROM ${AppDbConstants.tableTransactions}
        WHERE (${AppDbConstants.colType} = ? OR ${AppDbConstants.colType} = ?)
          AND ${AppDbConstants.colTransactionDate} >= ? AND ${AppDbConstants.colTransactionDate} < ?
        GROUP BY ${AppDbConstants.colCategoryName}
        HAVING net_spent > 0
        ORDER BY net_spent DESC
      ''',
        [
          AppConstants.typeExpense,
          AppConstants.typeRefund,
          AppConstants.typeExpense,
          AppConstants.typeExpense,
          AppConstants.typeRefund,
          currentMonthStart,
          currentMonthEnd,
        ],
      );

      final breakdown = <CategorySpendSummary>[];
      int totalNetCatPaise = 0;
      for (final row in catAggRows) {
        totalNetCatPaise += MoneyMath.paiseFromDb(row['net_spent']);
      }
      final totalNetCat = MoneyMath.fromPaise(totalNetCatPaise);
      for (final row in catAggRows) {
        final name = row['cat_name'] as String? ?? 'Other';
        final spentPaise = math.max(0, MoneyMath.paiseFromDb(row['net_spent']));
        final spent = MoneyMath.fromPaise(spentPaise);
        final cnt = (row['tx_count'] as num?)?.toInt() ?? 0;
        final cat =
            catByName[name] ??
            CategoryModel(
              name: name,
              iconKey: 'other',
              colorHex: '#8791A3',
              createdAt: now,
            );
        breakdown.add(
          CategorySpendSummary(
            category: cat,
            spentAmount: spent,
            percentage: totalNetCat > 0 ? (spent / totalNetCat) * 100 : 0,
            transactionCount: cnt,
          ),
        );
      }

      // Recent transactions (top 6)
      final recentRows = await db.query(
        AppDbConstants.tableTransactions,
        orderBy:
            '${AppDbConstants.colTransactionDate} DESC, ${AppDbConstants.colId} DESC',
        limit: 6,
      );
      final recentTransactions = recentRows
          .map(TransactionModel.fromMap)
          .toList();

      // SMS detected count
      final smsCountRows = await db.rawQuery(
        '''
        SELECT COUNT(*) AS cnt
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colDetectionSource} = ?
      ''',
        [AppConstants.sourceSms],
      );
      final detectedCount =
          (smsCountRows.first['cnt'] as num?)?.toInt() ?? 0;

      return DashboardSummaryModel(
        monthKey: monthKey,
        availableBalance: availableBalance,
        monthlyIncome: monthlyIncome,
        monthlyExpense: monthlyExpense,
        previousMonthExpense: prevExpense,
        expenseChangePercent: changePct,
        totalBudgetLimit: totalBudgetLimit,
        weeklySeries: weeklySeries,
        categoryBreakdown: breakdown,
        recentTransactions: recentTransactions,
        autoTrackingActive:
            AppSp.isAutoTrackingEnabled && AppSp.isSmsPermissionGranted,
        hasSmsPermission: AppSp.isSmsPermissionGranted,
        detectedSmsTransactions: detectedCount,
        lastScanTime: AppSp.lastScanTime,
      );
    } catch (e) {
      throw LocalException('Unable to load dashboard summary', cause: e);
    }
  }

  DateTime _endOfMonth(String monthKey) {
    final parts = monthKey.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    return DateTime(year, month + 1, 0);
  }

  String _getNextMonthFirstDay(String monthKey) {
    final parts = monthKey.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    
    if (month == 12) {
      return '${year + 1}-01-01';
    } else {
      final nextMonthStr = (month + 1).toString().padLeft(2, '0');
      return '$year-$nextMonthStr-01';
    }
  }
}
