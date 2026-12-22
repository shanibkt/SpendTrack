import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/dashboard/dashboard_summary_model.dart';
import '../../../data/models/insights/insights_summary_model.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/money_math.dart';
import '../app_database.dart';
import '../local_exception.dart';

class InsightsLocalService {
  Future<InsightsSummaryModel> fetchInsights({
    required InsightsPeriod period,
  }) async {
    try {
      final db = await AppDatabase().database;
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final weekStart = todayStart.subtract(const Duration(days: 6));
      final monthStart = DateTime(now.year, now.month, 1);
      final yearStart = DateTime(now.year, 1, 1);

      Future<double> sumExpenseSince(DateTime start) async {
        final rows = await db.rawQuery(
          '''
          SELECT COALESCE(SUM(CASE
            WHEN ${AppDbConstants.colType} = ? THEN ${AppDbConstants.colAmount}
            WHEN ${AppDbConstants.colType} = ? THEN -${AppDbConstants.colAmount}
            ELSE 0
          END), 0) AS total
          FROM ${AppDbConstants.tableTransactions}
          WHERE (${AppDbConstants.colType} = ? OR ${AppDbConstants.colType} = ?)
            AND ${AppDbConstants.colTransactionDate} >= ?
        ''',
          [
            AppConstants.typeExpense,
            AppConstants.typeRefund,
            AppConstants.typeExpense,
            AppConstants.typeRefund,
            start.toIso8601String(),
          ],
        );
        return MoneyMath.fromPaise(
          math.max(0, MoneyMath.paiseFromDb(rows.first['total'])),
        );
      }

      final dailyExpenses = await sumExpenseSince(todayStart);
      final weeklyExpenses = await sumExpenseSince(weekStart);
      final monthlyExpenses = await sumExpenseSince(monthStart);
      final yearlyExpenses = await sumExpenseSince(yearStart);

      final DateTime periodStart;
      final int daySpan;
      switch (period) {
        case InsightsPeriod.daily:
          periodStart = todayStart;
          daySpan = 1;
          break;
        case InsightsPeriod.weekly:
          periodStart = weekStart;
          daySpan = 7;
          break;
        case InsightsPeriod.monthly:
          periodStart = monthStart;
          daySpan = now.day.clamp(1, 31);
          break;
        case InsightsPeriod.yearly:
          periodStart = yearStart;
          daySpan = DateTime(now.year, 12, 31).difference(yearStart).inDays + 1;
          break;
      }

      // Period income & expenses
      final periodTotals = await db.rawQuery(
        '''
        SELECT
          ${AppDbConstants.colType} AS tx_type,
          COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS total
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colTransactionDate} >= ?
        GROUP BY ${AppDbConstants.colType}
      ''',
        [periodStart.toIso8601String()],
      );

      int periodIncomePaise = 0;
      int periodExpensePaise = 0;
      int periodRefundPaise = 0;
      for (final row in periodTotals) {
        final t = row['tx_type'] as String? ?? '';
        final p = MoneyMath.paiseFromDb(row['total']);
        if (t == AppConstants.typeIncome) {
          periodIncomePaise += p;
        } else if (t == AppConstants.typeExpense) {
          periodExpensePaise += p;
        } else if (t == AppConstants.typeRefund) {
          periodRefundPaise += p;
        }
      }
      final periodIncome = MoneyMath.fromPaise(periodIncomePaise);
      final periodExpenses = MoneyMath.fromPaise(
        math.max(0, periodExpensePaise - periodRefundPaise),
      );

      // Monthly savings rate (strictly derived from actual monthly income & net expense)
      final monthIncomeRows = await db.rawQuery(
        '''
        SELECT COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS total
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colType} = ?
          AND ${AppDbConstants.colTransactionDate} >= ?
      ''',
        [AppConstants.typeIncome, monthStart.toIso8601String()],
      );
      final monthlyIncome = MoneyMath.fromDbPaise(monthIncomeRows.first['total']);
      final monthlySavingsRate = monthlyIncome > 0
          ? ((MoneyMath.subtract(monthlyIncome, monthlyExpenses) /
                        monthlyIncome) *
                    100)
                .clamp(-100.0, 100.0)
          : 0.0;

      final avgDaily = daySpan > 0 ? periodExpenses / daySpan : 0.0;

      // Trend series tailored to period
      final trendSeries = await _buildTrendSeries(db, period, now);

      // Category breakdown for period
      final catRows = await db.query(AppDbConstants.tableCategories);
      final catByName = {
        for (final row in catRows)
          (row[AppDbConstants.colName] as String): CategoryModel.fromMap(row),
      };

      final catAgg = await db.rawQuery(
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
          AND ${AppDbConstants.colTransactionDate} >= ?
        GROUP BY ${AppDbConstants.colCategoryName}
        HAVING total_spent > 0
        ORDER BY total_spent DESC
      ''',
        [
          AppConstants.typeExpense,
          AppConstants.typeRefund,
          AppConstants.typeExpense,
          AppConstants.typeExpense,
          AppConstants.typeRefund,
          periodStart.toIso8601String(),
        ],
      );

      final categoryBreakdown = <CategorySpendSummary>[];
      for (final row in catAgg) {
        final name = row['cat_name'] as String? ?? 'Other';
        final spent = MoneyMath.fromDbPaise(row['total_spent']);
        final cnt = (row['tx_count'] as num?)?.toInt() ?? 0;
        final cat =
            catByName[name] ??
            CategoryModel(
              name: name,
              iconKey: 'other',
              colorHex: '#8791A3',
              createdAt: now,
            );
        categoryBreakdown.add(
          CategorySpendSummary(
            category: cat,
            spentAmount: spent,
            percentage: periodExpenses > 0 ? (spent / periodExpenses) * 100 : 0,
            transactionCount: cnt,
          ),
        );
      }

      // Top Merchants
      final merchantRows = await db.rawQuery(
        '''
        SELECT
          ${AppDbConstants.colMerchant} AS merchant,
          ${AppDbConstants.colCategoryName} AS cat_name,
          COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS total_spent,
          COUNT(*) AS tx_count
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colType} = ?
          AND ${AppDbConstants.colTransactionDate} >= ?
        GROUP BY ${AppDbConstants.colMerchant}
        ORDER BY total_spent DESC
        LIMIT 5
      ''',
        [AppConstants.typeExpense, periodStart.toIso8601String()],
      );

      final topMerchants = merchantRows.map((row) {
        final catName = row['cat_name'] as String? ?? 'Other';
        final cat = catByName[catName];
        return MerchantSpendItem(
          merchant: row['merchant'] as String? ?? 'Merchant',
          categoryName: catName,
          iconKey: cat?.iconKey ?? 'other',
          colorHex: cat?.colorHex ?? '#4C7DFF',
          totalAmount: MoneyMath.fromDbPaise(row['total_spent']),
          transactionCount: (row['tx_count'] as num?)?.toInt() ?? 0,
        );
      }).toList();

      // Highest Spending Days
      final dayRows = await db.rawQuery(
        '''
        SELECT
          substr(${AppDbConstants.colTransactionDate}, 1, 10) AS day_str,
          COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS total_spent,
          COUNT(*) AS tx_count
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colType} = ?
          AND ${AppDbConstants.colTransactionDate} >= ?
        GROUP BY day_str
        ORDER BY total_spent DESC
        LIMIT 4
      ''',
        [AppConstants.typeExpense, periodStart.toIso8601String()],
      );

      final highestDays = dayRows.map((row) {
        final parsed =
            DateTime.tryParse(row['day_str'] as String? ?? '') ?? now;
        return DaySpendItem(
          date: parsed,
          totalAmount: MoneyMath.fromDbPaise(row['total_spent']),
          transactionCount: (row['tx_count'] as num?)?.toInt() ?? 0,
        );
      }).toList();

      return InsightsSummaryModel(
        period: period,
        dailyExpenses: dailyExpenses,
        weeklyExpenses: weeklyExpenses,
        monthlyExpenses: monthlyExpenses,
        yearlyExpenses: yearlyExpenses,
        periodIncome: periodIncome,
        periodExpenses: periodExpenses,
        averageDailySpend: avgDaily,
        monthlySavingsRate: monthlySavingsRate,
        trendSeries: trendSeries,
        categoryBreakdown: categoryBreakdown,
        topMerchants: topMerchants,
        highestSpendingDays: highestDays,
      );
    } catch (e) {
      throw LocalException('Unable to compute financial insights', cause: e);
    }
  }

  Future<List<DailySpendPoint>> _buildTrendSeries(
    dynamic db,
    InsightsPeriod period,
    DateTime now,
  ) async {
    final points = <DailySpendPoint>[];

    if (period == InsightsPeriod.yearly) {
      // All 12 months of the year (Jan to Dec)
      for (int mNum = 1; mNum <= 12; mNum++) {
        final m = DateTime(now.year, mNum, 1);
        final key = '${m.year}-${m.month.toString().padLeft(2, '0')}';
        final rows = await db.rawQuery(
          '''
          SELECT
            ${AppDbConstants.colType} AS tx_type,
            COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS val
          FROM ${AppDbConstants.tableTransactions}
          WHERE substr(${AppDbConstants.colTransactionDate}, 1, 7) = ?
          GROUP BY ${AppDbConstants.colType}
        ''',
          [key],
        ) as List<Map<String, Object?>>;

        int expPaise = 0;
        int refPaise = 0;
        int incPaise = 0;
        for (final r in rows) {
          final t = r['tx_type'] as String? ?? '';
          final p = MoneyMath.paiseFromDb(r['val']);
          if (t == AppConstants.typeExpense) expPaise += p;
          if (t == AppConstants.typeRefund) refPaise += p;
          if (t == AppConstants.typeIncome) incPaise += p;
        }
        points.add(
          DailySpendPoint(
            date: m,
            label: DateFormat('MMM').format(m),
            expense: MoneyMath.fromPaise(math.max(0, expPaise - refPaise)),
            income: MoneyMath.fromPaise(incPaise),
          ),
        );
      }
      return points;
    }

    if (period == InsightsPeriod.monthly) {
      // Weekly buckets (W1..W5) across the entire current month so totals match 100%
      final monthStart = DateTime(now.year, now.month, 1);
      final monthEnd = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
      int weekIndex = 1;
      DateTime cursor = monthStart;
      while (!cursor.isAfter(monthEnd)) {
        final bucketEndDay = math.min(cursor.day + 6, monthEnd.day);
        final bucketEnd = DateTime(
          now.year,
          now.month,
          bucketEndDay,
          23,
          59,
          59,
        );
        final rows = await db.rawQuery(
          '''
          SELECT
            ${AppDbConstants.colType} AS tx_type,
            COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS val
          FROM ${AppDbConstants.tableTransactions}
          WHERE ${AppDbConstants.colTransactionDate} >= ?
            AND ${AppDbConstants.colTransactionDate} <= ?
          GROUP BY ${AppDbConstants.colType}
        ''',
          [cursor.toIso8601String(), bucketEnd.toIso8601String()],
        ) as List<Map<String, Object?>>;

        int expPaise = 0;
        int refPaise = 0;
        int incPaise = 0;
        for (final r in rows) {
          final t = r['tx_type'] as String? ?? '';
          final p = MoneyMath.paiseFromDb(r['val']);
          if (t == AppConstants.typeExpense) expPaise += p;
          if (t == AppConstants.typeRefund) refPaise += p;
          if (t == AppConstants.typeIncome) incPaise += p;
        }
        points.add(
          DailySpendPoint(
            date: cursor,
            label: 'W$weekIndex',
            expense: MoneyMath.fromPaise(math.max(0, expPaise - refPaise)),
            income: MoneyMath.fromPaise(incPaise),
          ),
        );
        weekIndex++;
        cursor = DateTime(now.year, now.month, bucketEndDay + 1);
        if (bucketEndDay >= monthEnd.day) break;
      }
      return points;
    }

    // Daily / Weekly -> 7-day series
    const count = 7;
    for (int i = count - 1; i >= 0; i--) {
      final d = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: i));
      final prefix = DateFormat('yyyy-MM-dd').format(d);
      final rows = await db.rawQuery(
        '''
        SELECT
          ${AppDbConstants.colType} AS tx_type,
          COALESCE(SUM(${AppDbConstants.colAmount}), 0) AS val
        FROM ${AppDbConstants.tableTransactions}
        WHERE substr(${AppDbConstants.colTransactionDate}, 1, 10) = ?
        GROUP BY ${AppDbConstants.colType}
      ''',
        [prefix],
      ) as List<Map<String, Object?>>;

      int expPaise = 0;
      int refPaise = 0;
      int incPaise = 0;
      for (final r in rows) {
        final t = r['tx_type'] as String? ?? '';
        final p = MoneyMath.paiseFromDb(r['val']);
        if (t == AppConstants.typeExpense) expPaise += p;
        if (t == AppConstants.typeRefund) refPaise += p;
        if (t == AppConstants.typeIncome) incPaise += p;
      }
      points.add(
        DailySpendPoint(
          date: d,
          label: DateFormat('E').format(d).substring(0, 3),
          expense: MoneyMath.fromPaise(math.max(0, expPaise - refPaise)),
          income: MoneyMath.fromPaise(incPaise),
        ),
      );
    }
    return points;
  }
}
