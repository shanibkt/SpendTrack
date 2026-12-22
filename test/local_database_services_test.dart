import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spend_track/data/models/budget/budget_model.dart';
import 'package:spend_track/data/models/category/category_model.dart';
import 'package:spend_track/data/models/insights/insights_summary_model.dart';
import 'package:spend_track/data/models/transaction/transaction_model.dart';
import 'package:spend_track/service/local_service/app_database.dart';
import 'package:spend_track/service/local_service/budget/budget_local_service.dart';
import 'package:spend_track/service/local_service/category/category_local_service.dart';
import 'package:spend_track/service/local_service/dashboard/dashboard_local_service.dart';
import 'package:spend_track/service/local_service/insights/insights_local_service.dart';
import 'package:spend_track/service/local_service/local_exception.dart';
import 'package:spend_track/service/local_service/settings/backup_local_service.dart';
import 'package:spend_track/service/local_service/sms/android_sms_channel.dart';
import 'package:spend_track/service/local_service/sms/sms_parser_engine.dart';
import 'package:spend_track/service/local_service/sms_tracking/sms_tracking_local_service.dart';
import 'package:spend_track/service/local_service/transaction/transaction_local_service.dart';
import 'package:spend_track/util/app_constants.dart';
import 'package:spend_track/util/app_db_constants.dart';
import 'package:spend_track/util/app_sp.dart';
import 'package:spend_track/util/common_methods.dart';
import 'package:spend_track/util/money_math.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSp.init();
    await AppDatabase().closeDatabase();
    AppDatabase().configureTestPath(inMemoryDatabasePath);
    await AppDatabase().database;
  });

  tearDown(() async {
    await AppDatabase().closeDatabase();
  });

  test(
    'clean first-run seeds 13 categories and 0 dummy transactions',
    () async {
      final catService = CategoryLocalService();
      final categories = await catService.fetchCategories();
      expect(categories.length, 13);

      final txService = TransactionLocalService();
      final bundle = await txService.fetchTransactions();
      expect(bundle.transactions, isEmpty);

      final dashboard = await DashboardLocalService().fetchDashboardSummary(
        monthKey: CommonMethods.currentMonthKey(),
      );
      expect(dashboard.availableBalance, isNull);
      expect(dashboard.monthlyExpense, 0);
    },
  );

  test(
    'live incoming SMS updates transactions and real account balance',
    () async {
      final smsService = SmsTrackingLocalService();
      final saved = await smsService.processIncomingSms(
        RawSmsMessage(
          id: 'live_1',
          sender: 'AD-HDFCBK',
          body: 'INR 640.00 debited from HDFC Bank A/c XX4821 via UPI to Zomato. Ref 4350912841. Avl Bal: INR 95,210.00.',
          receivedAt: DateTime.now(),
        ),
      );

      expect(saved, isNotNull);
      expect(saved!.amount, 640.0);

      final dashboard = await DashboardLocalService().fetchDashboardSummary(
        monthKey: CommonMethods.currentMonthKey(),
      );
      expect(dashboard.availableBalance, 95210.0);
      expect(dashboard.monthlyExpense, 640.0);
    },
  );

  test(
    'supports CRUD transactions, search, and learned merchant rules',
    () async {
      final txService = TransactionLocalService();
      final now = DateTime.now();
      final id = await txService.insertTransaction(
        TransactionModel(
          amount: 499,
          type: AppConstants.typeExpense,
          categoryName: 'Food & Dining',
          merchant: 'Third Wave Roasters',
          transactionDate: now,
          paymentMethod: 'UPI',
          createdAt: now,
          updatedAt: now,
        ),
      );
      expect(id, isNotEmpty);

      final fetched = await txService.fetchTransactionById(id);
      await txService.updateTransaction(
        fetched!.copyWith(categoryName: 'Personal Care'),
      );

      // Next SMS from same merchant inherits learned rule
      final smsService = SmsTrackingLocalService();
      final nextTx = await smsService.processIncomingSms(
        RawSmsMessage(
          id: 'live_2',
          sender: 'AD-HDFCBK',
          body: 'INR 310.00 debited from HDFC Bank A/c XX4821 via UPI to Third Wave Roasters. Ref 4350919999.',
          receivedAt: now,
        ),
      );
      expect(nextTx?.categoryName, 'Personal Care');

      await txService.deleteTransaction(id);
      expect(await txService.fetchTransactionById(id), isNull);
    },
  );

  test(
    'computes budgets, dashboard summary, and insights when demo seeded',
    () async {
      await AppDatabase().resetAllUserData(reseedSampleData: true);

      final monthKey = CommonMethods.currentMonthKey();
      final budgetService = BudgetLocalService();
      await budgetService.saveBudget(
        BudgetModel(
          categoryName: 'Healthcare',
          limitAmount: 3000,
          monthKey: monthKey,
          createdAt: DateTime.now(),
        ),
      );

      final budgetOverview = await budgetService.fetchMonthlyBudgetOverview(
        monthKey: monthKey,
      );
      expect(
        budgetOverview.items.any((b) => b.budget.categoryName == 'Healthcare'),
        isTrue,
      );

      final insights = await InsightsLocalService().fetchInsights(
        period: InsightsPeriod.monthly,
      );
      expect(insights.topMerchants, isNotEmpty);
      expect(insights.highestSpendingDays, isNotEmpty);
    },
  );

  test('restores JSON backup payload atomically', () async {
    final backupService = BackupLocalService();
    final now = DateTime.now().toIso8601String();
    final payload = jsonEncode({
      'app': 'SpendTrack',
      'schemaVersion': 2,
      'exportedAt': now,
      'transactions': [
        {
          'amount': 950.0,
          'type': 'expense',
          'category_name': 'Groceries',
          'merchant': 'Backup Test Store',
          'transaction_date': now,
          'payment_method': 'UPI',
          'detection_source': 'manual',
          'created_at': now,
          'updated_at': now,
        },
      ],
    });

    final count = await backupService.restoreBackupFromJson(payload);
    expect(count, 1);

    final bundle = await TransactionLocalService().fetchTransactions();
    expect(bundle.transactions.length, 1);
    expect(bundle.transactions.first.merchant, 'Backup Test Store');
  });

  test('BUG-03 & BUG-07: duplicate detection across hour boundary, two legit same-hour txns, and monotonic balance', () async {
    final smsService = SmsTrackingLocalService();
    final baseTime = DateTime(2026, 12, 18, 10, 59, 59);

    // Legit payment 1 (no ref)
    final p1 = await smsService.processIncomingSms(
      RawSmsMessage(
        id: 't1',
        sender: 'AD-HDFCBK',
        body: 'INR 20.00 debited from HDFC A/c XX4821 at Chai Point. Avl Bal INR 10,000.00.',
        receivedAt: baseTime,
      ),
    );
    expect(p1, isNotNull);

    // Duplicate of p1 arriving 5 seconds later across hour boundary (11:00:04)
    final dupAcrossHour = await smsService.processIncomingSms(
      RawSmsMessage(
        id: 't1_dup',
        sender: 'AD-HDFCBK',
        body: 'INR 20.00 debited from HDFC A/c XX4821 at Chai Point. Avl Bal INR 10,000.00.',
        receivedAt: baseTime.add(const Duration(seconds: 5)),
      ),
    );
    expect(dupAcrossHour, isNull);

    // Legitimate second coffee 5 minutes later (same hour 11, identical body, no ref)
    final p2 = await smsService.processIncomingSms(
      RawSmsMessage(
        id: 't2',
        sender: 'AD-HDFCBK',
        body: 'INR 20.00 debited from HDFC A/c XX4821 at Chai Point. Avl Bal INR 9,980.00.',
        receivedAt: baseTime.add(const Duration(minutes: 5)),
      ),
    );
    expect(p2, isNotNull);

    // Older historical SMS should NOT overwrite newer ₹9,980.00 balance
    final older = await smsService.processIncomingSms(
      RawSmsMessage(
        id: 't0',
        sender: 'AD-HDFCBK',
        body: 'INR 100.00 debited from HDFC A/c XX4821 at Metro. Ref 99001122. Avl Bal INR 50,000.00.',
        receivedAt: baseTime.subtract(const Duration(days: 1)),
      ),
    );
    expect(older, isNotNull);

    final dash = await DashboardLocalService().fetchDashboardSummary(
      monthKey: '2026-12',
    );
    expect(dash.availableBalance, 9980.0);
  });

  test('BUG-04 & BUG-05: refunds offset net expense/budgets/categories without inflating income & MoneyMath paise precision', () async {
    expect(MoneyMath.add(0.1, 0.2), 0.3);
    expect(MoneyMath.subtract(999.99, 999.98), 0.01);

    final txService = TransactionLocalService();
    final now = DateTime.now();
    final monthKey = CommonMethods.currentMonthKey(now);

    await txService.insertTransaction(
      TransactionModel(
        amount: 50000,
        type: AppConstants.typeIncome,
        categoryName: 'Other',
        merchant: 'Employer Salary',
        transactionDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await txService.insertTransaction(
      TransactionModel(
        amount: 3499,
        type: AppConstants.typeExpense,
        categoryName: 'Shopping',
        merchant: 'Amazon India',
        transactionDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await txService.insertTransaction(
      TransactionModel(
        amount: 1299,
        type: AppConstants.typeRefund,
        categoryName: 'Shopping',
        merchant: 'Amazon Refund',
        transactionDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await txService.insertTransaction(
      TransactionModel(
        amount: 10000,
        type: AppConstants.typeTransfer,
        categoryName: 'Other',
        merchant: 'Self Transfer',
        transactionDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final dash = await DashboardLocalService().fetchDashboardSummary(
      monthKey: monthKey,
    );
    expect(dash.monthlyIncome, 50000);
    expect(dash.monthlyExpense, 2200);
    expect(dash.monthlySavings, 47800);

    final budgetService = BudgetLocalService();
    await budgetService.saveBudget(
      BudgetModel(
        categoryName: 'Shopping',
        limitAmount: 5000,
        monthKey: monthKey,
        createdAt: now,
      ),
    );
    final budgetOverview = await budgetService.fetchMonthlyBudgetOverview(
      monthKey: monthKey,
    );
    expect(budgetOverview.items.first.spentAmount, 2200);
  });

  test('BUG-06 & BUG-08: invalid backup rejected atomically and category rename cascades to merchant_rules', () async {
    final backupService = BackupLocalService();
    final txService = TransactionLocalService();
    final catService = CategoryLocalService();
    final now = DateTime.now();

    final customCatId = await catService.createCategory(
      CategoryModel(
        name: 'Coffee Club',
        iconKey: 'food',
        colorHex: '#F59E0B',
        isDefault: false,
        createdAt: now,
      ),
    );

    final txId = await txService.insertTransaction(
      TransactionModel(
        amount: 250,
        type: AppConstants.typeExpense,
        categoryId: customCatId,
        categoryName: 'Coffee Club',
        merchant: 'Araku Coffee',
        transactionDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
    final savedTx = await txService.fetchTransactionById(txId);
    await txService.updateTransaction(savedTx!);

    await catService.updateCategory(
      updated: CategoryModel(
        id: customCatId,
        name: 'Specialty Coffee',
        iconKey: 'food',
        colorHex: '#F59E0B',
        isDefault: false,
        createdAt: now,
      ),
      previousName: 'Coffee Club',
    );

    final smsTx = await SmsTrackingLocalService().processIncomingSms(
      RawSmsMessage(
        id: 'rule_cascade',
        sender: 'AD-HDFCBK',
        body:
            'INR 320.00 debited from HDFC A/c XX4821 via UPI to Araku Coffee.',
        receivedAt: now,
      ),
    );
    expect(smsTx?.categoryName, 'Specialty Coffee');

    // Corrupt backup must throw LocalException without wiping existing records
    await expectLater(
      () => backupService.restoreBackupFromJson(
        jsonEncode({
          'app': 'SpendTrack',
          'transactions': [
            {'amount': -50, 'merchant': '', 'transaction_date': 'bad-date'},
          ],
        }),
      ),
      throwsA(isA<LocalException>()),
    );
    final stillIntact = await txService.fetchTransactions();
    expect(stillIntact.transactions.length, 2);
  });

  test('v1 -> v2 database migration preserves existing transactions safely', () async {
    await AppDatabase().closeDatabase();
    final tempDir = await Directory.systemTemp.createTemp('pf_mig_test');
    final dbFile = '${tempDir.path}/mig.db';

    // Create v1 schema manually without v2 tables
    final v1 = await openDatabase(
      dbFile,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE ${AppDbConstants.tableCategories} (
            ${AppDbConstants.colId} INTEGER PRIMARY KEY AUTOINCREMENT,
            ${AppDbConstants.colName} TEXT NOT NULL UNIQUE,
            ${AppDbConstants.colIconCode} TEXT NOT NULL,
            ${AppDbConstants.colColorHex} TEXT NOT NULL,
            ${AppDbConstants.colIsDefault} INTEGER NOT NULL DEFAULT 0,
            ${AppDbConstants.colSortOrder} INTEGER NOT NULL DEFAULT 0,
            ${AppDbConstants.colCreatedAt} TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE ${AppDbConstants.tableTransactions} (
            ${AppDbConstants.colId} INTEGER PRIMARY KEY AUTOINCREMENT,
            ${AppDbConstants.colAmount} REAL NOT NULL,
            ${AppDbConstants.colType} TEXT NOT NULL,
            ${AppDbConstants.colCategoryId} INTEGER,
            ${AppDbConstants.colCategoryName} TEXT NOT NULL,
            ${AppDbConstants.colMerchant} TEXT NOT NULL,
            ${AppDbConstants.colDescription} TEXT,
            ${AppDbConstants.colTransactionDate} TEXT NOT NULL,
            ${AppDbConstants.colAccountMask} TEXT,
            ${AppDbConstants.colBankName} TEXT,
            ${AppDbConstants.colPaymentMethod} TEXT NOT NULL DEFAULT 'UPI',
            ${AppDbConstants.colReferenceNumber} TEXT,
            ${AppDbConstants.colDetectionSource} TEXT NOT NULL DEFAULT 'manual',
            ${AppDbConstants.colOriginalSms} TEXT,
            ${AppDbConstants.colSmsSender} TEXT,
            ${AppDbConstants.colSmsHash} TEXT UNIQUE,
            ${AppDbConstants.colNotes} TEXT,
            ${AppDbConstants.colCreatedAt} TEXT NOT NULL,
            ${AppDbConstants.colUpdatedAt} TEXT NOT NULL
          )
        ''');
        final now = DateTime.now().toIso8601String();
        await db.insert(AppDbConstants.tableTransactions, {
          AppDbConstants.colAmount: 199.0,
          AppDbConstants.colType: AppConstants.typeExpense,
          AppDbConstants.colCategoryName: 'Other',
          AppDbConstants.colMerchant: 'Legacy v1 Merchant',
          AppDbConstants.colTransactionDate: now,
          AppDbConstants.colCreatedAt: now,
          AppDbConstants.colUpdatedAt: now,
        });
      },
    );
    await v1.close();

    // Open via AppDatabase (v2) and verify data + v2 tables
    AppDatabase().configureTestPath(dbFile);
    final upgradedDb = await AppDatabase().database;
    final rows = await upgradedDb.query(AppDbConstants.tableTransactions);
    expect(rows.length, 1);
    expect(rows.first[AppDbConstants.colMerchant], 'Legacy v1 Merchant');

    final tables = await upgradedDb.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name IN ('${AppDbConstants.tableAccounts}', '${AppDbConstants.tableMerchantRules}')",
    );
    expect(tables.length, 2);

    await AppDatabase().closeDatabase();
    AppDatabase().configureTestPath(inMemoryDatabasePath);
    await tempDir.delete(recursive: true);
  });

  test('restores Budgetify 10-column CSV export including quoted notes, duplicate timestamps, and new categories', () async {
    final backupService = BackupLocalService();
    const csvSample = '\uFEFFMonth,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes\n'
        'December 2026,21 Dec 2026,20:03,Debit,30.00,Tea & Snack,,,Airtel Payments Bank,\n'
        'December 2026,21 Dec 2026,13:12,Debit,509.00,Shopping,UPI Transfer,XX931,Canara Bank,\n'
        'December 2026,18 Dec 2026,13:52,Debit,200.00,Food & Dining,,,Manual entry,\n'
        'December 2026,16 Dec 2026,23:00,Credit,54.00,Bills & Utilities,,,Airtel Payments Bank,\n'
        'December 2026,16 Dec 2026,23:00,Credit,54.00,Bills & Utilities,,,Airtel Payments Bank,\n'
        'December 2026,16 Dec 2026,10:45,Credit,38.25,Bills & Utilities,,,Airtel Payments Bank,\n'
        'December 2026,15 Dec 2026,11:00,Debit,120.50,,,,Airtel Payments Bank,"assignment, record thah"\n';

    final imported = await backupService.restoreBackupFromCsv(csvSample);
    expect(imported, 7);

    final cats = await CategoryLocalService().fetchCategories();
    expect(cats.any((c) => c.name == 'Tea & Snack'), isTrue);

    final txBundle = await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
      perPage: 50,
    );
    expect(txBundle.transactions.length, 7);
    expect(txBundle.totalIncome, 146.25); // 54 + 54 + 38.25
    expect(txBundle.totalExpense, 859.50); // 30 + 509 + 200 + 120.50

    final notesTx = txBundle.transactions.firstWhere(
      (t) => t.notes == 'assignment, record thah',
    );
    expect(notesTx.categoryName, 'Other');
    expect(notesTx.amount, 120.50);

    final manualTx = txBundle.transactions.firstWhere(
      (t) => t.amount == 200.00,
    );
    expect(manualTx.detectionSource, AppConstants.sourceManual);
    expect(manualTx.bankName, isNull);
    expect(manualTx.paymentMethod, 'Cash');

    final shoppingTx = txBundle.transactions.firstWhere(
      (t) => t.categoryName == 'Shopping',
    );
    expect(shoppingTx.merchant, 'UPI Transfer');
    expect(shoppingTx.accountMask, 'XX931');
    expect(shoppingTx.bankName, 'Canara Bank');

    // Verify exportTransactionsCsv format and round-trip compatibility
    final exportedCsv = await backupService.buildTransactionsCsvContent();
    expect(
      exportedCsv,
      contains('Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes'),
    );
    expect(exportedCsv, contains('120.50'));
    expect(exportedCsv, contains('"assignment, record thah"'));

    final roundTripCount = await backupService.restoreBackupFromCsv(exportedCsv);
    expect(roundTripCount, 7);

    // Verify full real export file if present in workspace
    final fullCsvFile = File('budgetify_export_20261222_1316.csv');
    if (await fullCsvFile.exists()) {
      final fullCount = await backupService.restoreBackupFromFile(
        fullCsvFile.path,
      );
      expect(fullCount, 974);

      final dash = await DashboardLocalService().fetchDashboardSummary(
        monthKey: '2026-12',
      );
      expect(dash.monthlyExpense, greaterThan(0));
      expect(dash.monthlyIncome, greaterThan(0));
    }
  });

  test('dashboard & insights tolerate legacy REAL/double balance values and compute exact rupee totals', () async {
    final db = await AppDatabase().database;
    await db.insert(AppDbConstants.tableAccounts, {
      AppDbConstants.colId: 'acc-double-test',
      AppDbConstants.colAccountMask: 'XX4821',
      AppDbConstants.colBankName: 'HDFC Bank',
      AppDbConstants.colLatestBalance: 500000.0, // legacy REAL in SQLite
      AppDbConstants.colBalanceUpdatedAt: DateTime.now().toIso8601String(),
    });

    final now = DateTime.now();
    await TransactionLocalService().insertTransaction(
      TransactionModel(
        amount: 250.75,
        type: AppConstants.typeExpense,
        categoryName: 'Food & Dining',
        merchant: 'Cafe Test',
        transactionDate: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final dash = await DashboardLocalService().fetchDashboardSummary(
      monthKey: CommonMethods.currentMonthKey(now),
    );
    expect(dash.availableBalance, 5000.0);
    expect(dash.monthlyExpense, 250.75);

    final catSummaries = await CategoryLocalService().fetchCategorySummaries(
      monthKey: CommonMethods.currentMonthKey(now),
    );
    final foodSummary = catSummaries.firstWhere(
      (c) => c.category.name == 'Food & Dining',
    );
    expect(foodSummary.spentAmount, 250.75);

    final insights = await InsightsLocalService().fetchInsights(
      period: InsightsPeriod.monthly,
    );
    expect(insights.monthlyExpenses, 250.75);
  });

  test('supports adding, updating, and clearing transaction notes', () async {
    final txService = TransactionLocalService();
    final now = DateTime.now();
    final id = await txService.insertTransaction(
      TransactionModel(
        amount: 50,
        type: AppConstants.typeExpense,
        categoryName: 'Bills & Utilities',
        merchant: 'hair cut',
        transactionDate: now,
        notes: 'hair cut',
        createdAt: now,
        updatedAt: now,
      ),
    );

    final loaded = await txService.fetchTransactionById(id);
    expect(loaded?.notes, 'hair cut');

    await txService.updateTransaction(
      loaded!.copyWith(notes: 'hair cut & trim'),
    );
    final updated = await txService.fetchTransactionById(id);
    expect(updated?.notes, 'hair cut & trim');

    await txService.updateTransaction(updated!.copyWith(clearNotes: true));
    final cleared = await txService.fetchTransactionById(id);
    expect(cleared?.notes, isNull);
  });

  test('scanSmsInbox with scanAll iterates through all inbox pages without limit', () async {
    final now = DateTime.now();
    final fakeChannel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: 'p1',
        sender: 'AD-HDFCBK',
        body: 'INR 120.00 debited from HDFC Bank A/c XX4821 via UPI to Swiggy. Ref 100001.',
        receivedAt: now,
      ),
      RawSmsMessage(
        id: 'p2',
        sender: 'AD-HDFCBK',
        body: '123456 is your OTP for login. Do not share.',
        receivedAt: now.subtract(const Duration(days: 120)),
      ),
      RawSmsMessage(
        id: 'p3',
        sender: 'VM-ICICIB',
        body: 'Rs 450.00 debited from ICICI A/c XX9034 to Zomato. UPI Ref 100002.',
        receivedAt: now.subtract(const Duration(days: 400)),
      ),
    ]);

    final smsService = SmsTrackingLocalService(smsChannel: fakeChannel);
    final progressCalls = <(int, int, int)>[];
    final result = await smsService.scanSmsInbox(
      scanAll: true,
      onProgress: (p, t, d) => progressCalls.add((p, t, d)),
    );

    expect(fakeChannel.pagesRequested, 3);
    expect(result.analyzedCount, 3);
    expect(result.detectedCount, 2);
    expect(result.ignoredCount, 1);
    expect(progressCalls.last, (3, 3, 2));
  });

  test('CSV import sets scan baseline and SMS scan deduplicates matching imported transactions without creating Bills & Utilities duplicates', () async {
    const csvSample = 'Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes\n'
        'December 2026,21 Dec 2026,20:03,Debit,30.00,Tea & Snack,,,Airtel Payments Bank,\n'
        'December 2026,21 Dec 2026,13:12,Debit,509.00,Shopping,UPI Transfer,XX931,Canara Bank,\n';

    final imported = await BackupLocalService().restoreBackupFromCsv(csvSample);
    expect(imported, 2);
    expect(BackupLocalService.isRestoringOrRecentlyRestored, isTrue);
    expect(AppSp.lastScanTime, DateTime(2026, 12, 21, 20, 3));

    final fakeChannel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: 'sms_airtel_1',
        sender: 'AD-AIRBNK',
        body: 'Rs 30.00 debited from Airtel Payments Bank A/c XX1234 via UPI to chai@ybl. Ref 998877.',
        receivedAt: DateTime(2026, 12, 21, 20, 3, 42),
      ),
      RawSmsMessage(
        id: 'sms_canara_1',
        sender: 'AD-CANBNK-S',
        body: 'Dear Customer, Acct XXX931 Dr. INR 509.00 on 21/12/26 to Flipkart Pay; UPI: 635576315399; Bal INR 851.82.',
        receivedAt: DateTime(2026, 12, 21, 13, 12, 15),
      ),
      RawSmsMessage(
        id: 'sms_new_1',
        sender: 'AD-AIRBNK',
        body: 'Rs 45.00 debited from Airtel Payments Bank A/c XX1234 via UPI to snacks@ybl. Ref 998899.',
        receivedAt: DateTime(2026, 12, 22, 10, 15, 0),
      ),
    ]);

    final scanResult = await SmsTrackingLocalService(
      smsChannel: fakeChannel,
    ).scanSmsInbox(scanAll: true);

    expect(scanResult.duplicateCount, 2);
    expect(scanResult.detectedCount, 1);

    final txBundle = await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
      perPage: 20,
    );
    expect(txBundle.transactions.length, 3);
    expect(
      txBundle.transactions.where((t) => t.amount == 30.0).single.categoryName,
      'Tea & Snack',
    );
    expect(
      txBundle.transactions.where((t) => t.amount == 509.0).single.categoryName,
      'Shopping',
    );
    expect(
      txBundle.transactions.where((t) => t.amount == 45.0).single.categoryName,
      'Other',
    );
  });
}

class _FakePagedSmsChannel extends AndroidSmsChannel {
  final List<RawSmsMessage> allMessages;
  int pagesRequested = 0;

  _FakePagedSmsChannel(this.allMessages);

  @override
  Future<SmsInboxPage> readInboxPage({
    int pageSize = 400,
    int offset = 0,
    int? sinceMs,
  }) async {
    pagesRequested++;
    if (offset >= allMessages.length) {
      return SmsInboxPage(
        messages: const [],
        totalCount: allMessages.length,
        nextOffset: offset,
        hasMore: false,
      );
    }
    // Emit 1 message per page to prove multi-page iteration works
    final nextOffset = offset + 1;
    return SmsInboxPage(
      messages: [allMessages[offset]],
      totalCount: allMessages.length,
      nextOffset: nextOffset,
      hasMore: nextOffset < allMessages.length,
    );
  }
}
