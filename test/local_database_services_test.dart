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

    // Verify exportTransactionsCsv format, merge dedupe, and replace round-trip
    final exportedCsv = await backupService.buildTransactionsCsvContent();
    expect(
      exportedCsv,
      contains('Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes'),
    );
    expect(exportedCsv, contains('Reference,Payment Method,Source,SmsId,SmsHash,TimestampMs'));
    expect(exportedCsv, contains('120.50'));
    expect(exportedCsv, contains('"assignment, record thah"'));

    final mergeResult = await backupService.restoreBackupFromCsvWithResult(
      exportedCsv,
    );
    expect(mergeResult.importedCount, 0);
    expect(mergeResult.skippedCount, 7);

    final roundTripCount = await backupService.restoreBackupFromCsv(
      exportedCsv,
      mode: ImportMode.replace,
    );
    expect(roundTripCount, 7);

    // Verify full real export file if present in workspace
    final fullCsvFile = File('budgetify_export_20261222_1316.csv');
    if (await fullCsvFile.exists()) {
      final fullCount = await backupService.restoreBackupFromFile(
        fullCsvFile.path,
        mode: ImportMode.replace,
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

  test('re-scanning skips already-read SMS in O(1) including OTPs and deleted scanned transactions', () async {
    final now = DateTime(2026, 12, 23, 12, 0);
    final fakeChannel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: '101',
        sender: 'AD-HDFCBK',
        body: 'INR 420.00 debited from HDFC Bank A/c XX4821 via UPI to Swiggy. Ref 55110022.',
        receivedAt: now,
      ),
      RawSmsMessage(
        id: '102',
        sender: 'VM-ICICIB',
        body: 'Rs 900.00 debited from ICICI A/c XX9034 to Amazon. Ref 55110033.',
        receivedAt: now.subtract(const Duration(minutes: 10)),
      ),
      RawSmsMessage(
        id: '103',
        sender: 'AD-HDFCBK',
        body: '123456 is your OTP. Do not share.',
        receivedAt: now.subtract(const Duration(minutes: 20)),
      ),
    ]);

    final smsService = SmsTrackingLocalService(smsChannel: fakeChannel);
    final first = await smsService.scanSmsInbox(scanAll: true);
    expect(first.detectedCount, 2);
    expect(first.ignoredCount, 1);
    expect(first.skippedAlreadyReadCount, 0);

    // Delete one scanned transaction; it must remain marked as read in processed_sms.
    await TransactionLocalService().deleteTransaction(
      first.newlyAddedTransactions.first.id!,
    );

    final second = await smsService.scanSmsInbox(scanAll: true);
    expect(second.detectedCount, 0);
    expect(second.duplicateCount, 0);
    expect(second.ignoredCount, 0);
    expect(second.skippedAlreadyReadCount, 3);

    final remaining = await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
    );
    expect(remaining.transactions.length, 1);
  });

  test('live broadcast SMS reconciles with delayed inbox SMS without duplicating and upgrades sms_id', () async {
    final baseTime = DateTime(2026, 12, 23, 14, 0, 0);
    final smsService = SmsTrackingLocalService(
      smsChannel: _FakePagedSmsChannel([
        RawSmsMessage(
          id: '2048',
          sender: 'AD-CANBNK-S',
          body: 'INR 350.00 debited from Canara Bank A/c XX931 to Metro.\nAvl Bal INR 4,200.00',
          // Simulate 3-minute SMSC-vs-inbox timestamp skew & newline normalization
          receivedAt: baseTime.add(const Duration(minutes: 3)),
        ),
      ]),
    );

    final liveSaved = await smsService.processIncomingSms(
      RawSmsMessage(
        id: 'live_99999_123',
        sender: 'AD-CANBNK',
        body: 'INR 350.00 debited from Canara Bank A/c XX931 to Metro. Avl Bal INR 4,200.00',
        receivedAt: baseTime,
      ),
    );
    expect(liveSaved, isNotNull);

    final scan1 = await smsService.scanSmsInbox(scanAll: true);
    expect(scan1.detectedCount, 0);
    expect(scan1.duplicateCount, 1);
    expect(scan1.linkedCount, 1);

    final txList = await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
    );
    expect(txList.transactions.length, 1);
    expect(txList.transactions.single.smsId, '2048');

    // Next scan skips real inbox sms_id in O(1)
    final scan2 = await smsService.scanSmsInbox(scanAll: true);
    expect(scan2.detectedCount, 0);
    expect(scan2.skippedAlreadyReadCount, 1);

    // Overview must NOT double-count linked reconciliation logs as a 2nd transaction
    final overview = await smsService.fetchOverview();
    expect(overview.validTransactions, 1);
  });

  test('imported CSV with bank aliases, midnight date, and 8m skew links without overriding or duplicating', () async {
    const csvSample =
        'Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes\n'
        'December 2026,21 Dec 2026,20:03,Debit,30.00,Tea & Snack,,,SBI,"morning chai"\n'
        'December 2026,21 Dec 2026,,Debit,1200.00,Fuel,Petrol,,BOB,"full tank"\n';

    final imported = await BackupLocalService().restoreBackupFromCsv(
      csvSample,
      mode: ImportMode.replace,
    );
    expect(imported, 2);

    final fakeChannel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: '501',
        sender: 'VM-SBIUPI',
        body: 'Rs 30.00 debited from State Bank of India A/c XX1234 via UPI to chai@ybl. Ref 77889911.',
        receivedAt: DateTime(2026, 12, 21, 20, 11, 20), // 8m20s later
      ),
      RawSmsMessage(
        id: '502',
        sender: 'AD-BOBSMS',
        body: 'INR 1,200.00 debited from Bank of Baroda A/c XX5678 at Shell Fuel. Ref 77889922.',
        receivedAt: DateTime(2026, 12, 21, 14, 22, 0), // same day as midnight CSV row
      ),
    ]);

    final service = SmsTrackingLocalService(smsChannel: fakeChannel);
    final scan1 = await service.scanSmsInbox(scanAll: true);
    expect(scan1.detectedCount, 0);
    expect(scan1.duplicateCount, 2);
    expect(scan1.linkedCount, 2);

    final txList = await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
    );
    expect(txList.transactions.length, 2);
    final chai = txList.transactions.firstWhere((t) => t.amount == 30.0);
    expect(chai.categoryName, 'Tea & Snack');
    expect(chai.notes, 'morning chai');
    expect(chai.smsId, '501');
    expect(chai.referenceNumber, '77889911');

    final fuel = txList.transactions.firstWhere((t) => t.amount == 1200.0);
    expect(fuel.categoryName, 'Fuel');
    expect(fuel.notes, 'full tank');
    expect(fuel.smsId, '502');
    expect(fuel.referenceNumber, '77889922');

    // Subsequent scan skips both in O(1)
    final scan2 = await service.scanSmsInbox(scanAll: true);
    expect(scan2.detectedCount, 0);
    expect(scan2.skippedAlreadyReadCount, 2);
  });

  test('replace CSV import preserves processed_sms history and JSON backup preserves read state', () async {
    final now = DateTime(2026, 12, 22, 10, 0);
    final fakeChannel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: '701',
        sender: 'AD-HDFCBK',
        body: 'INR 500.00 debited from HDFC Bank A/c XX4821 via UPI to Swiggy. Ref 88112233.',
        receivedAt: now,
      ),
      RawSmsMessage(
        id: '702',
        sender: 'AD-HDFCBK',
        body: '998877 is your OTP for login. Do not share.',
        receivedAt: now.subtract(const Duration(minutes: 5)),
      ),
    ]);

    final smsService = SmsTrackingLocalService(smsChannel: fakeChannel);
    final first = await smsService.scanSmsInbox(scanAll: true);
    expect(first.detectedCount, 1);
    expect(first.ignoredCount, 1);

    final backupService = BackupLocalService();
    final exportedCsv = await backupService.buildTransactionsCsvContent();

    // Replace transactions from CSV; OTP and parsed SMS history must remain intact.
    final replaced = await backupService.restoreBackupFromCsv(
      exportedCsv,
      mode: ImportMode.replace,
    );
    expect(replaced, 1);

    final afterCsvScan = await smsService.scanSmsInbox(scanAll: true);
    expect(afterCsvScan.detectedCount, 0);
    expect(afterCsvScan.skippedAlreadyReadCount, 2);

    // Verify manual Cash tx is NOT swallowed by bank SMS and two distinct SMS remain distinct.
    await TransactionLocalService().insertTransaction(
      TransactionModel(
        amount: 30,
        type: AppConstants.typeExpense,
        categoryName: 'Tea & Snack',
        merchant: 'Street Tea',
        paymentMethod: 'Cash',
        detectionSource: AppConstants.sourceManual,
        transactionDate: DateTime(2026, 12, 23, 20, 3),
        createdAt: now,
        updatedAt: now,
      ),
    );
    final distinctChannel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: '801',
        sender: 'AD-HDFCBK',
        body: 'INR 30.00 debited from HDFC Bank A/c XX4821 via UPI to Shop A. Ref 11112222.',
        receivedAt: DateTime(2026, 12, 23, 20, 3, 10),
      ),
      RawSmsMessage(
        id: '802',
        sender: 'AD-HDFCBK',
        body: 'INR 30.00 debited from HDFC Bank A/c XX4821 via UPI to Shop B. Ref 33334444.',
        receivedAt: DateTime(2026, 12, 23, 20, 5, 10),
      ),
    ]);
    final distinctScan = await SmsTrackingLocalService(
      smsChannel: distinctChannel,
    ).scanSmsInbox(scanAll: true);
    expect(distinctScan.detectedCount, 2);

    final allThirty = (await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
    )).transactions.where((t) => t.amount == 30.0).toList();
    expect(allThirty.length, 3);

    // JSON backup export -> replace restore must preserve processed_sms & sms_logs
    final db = await AppDatabase().database;
    final jsonBackup = jsonEncode({
      'app': 'SpendTrack',
      'schemaVersion': AppDbConstants.dbVersion,
      'exportedAt': now.toIso8601String(),
      'categories': await db.query(AppDbConstants.tableCategories),
      'transactions': await db.query(AppDbConstants.tableTransactions),
      'budgets': await db.query(AppDbConstants.tableBudgets),
      'bank_senders': await db.query(AppDbConstants.tableBankSenders),
      'accounts': await db.query(AppDbConstants.tableAccounts),
      'merchant_rules': await db.query(AppDbConstants.tableMerchantRules),
      'sms_logs': await db.query(AppDbConstants.tableSmsLogs),
      'processed_sms': await db.query(AppDbConstants.tableProcessedSms),
    });

    final jsonMerge = await backupService.restoreBackupFromJsonWithResult(
      jsonBackup,
    );
    expect(jsonMerge.importedCount, 0);
    expect(jsonMerge.skippedCount, 4);

    final jsonReplace = await backupService.restoreBackupFromJsonWithResult(
      jsonBackup,
      mode: ImportMode.replace,
    );
    expect(jsonReplace.importedCount, 4);

    final afterJsonScan = await smsService.scanSmsInbox(scanAll: true);
    expect(afterJsonScan.detectedCount, 0);
    expect(afterJsonScan.skippedAlreadyReadCount, 2);
  });

  test('detectTransfers toggle change does not duplicate transaction with same reference number', () async {
    final now = DateTime(2026, 12, 23, 15, 0);
    final sms = RawSmsMessage(
      id: 'trf_ref_1',
      sender: 'AD-HDFCBK',
      body: 'INR 2,000.00 debited from A/c XX4821 towards Credit Card bill payment. Ref 44556677.',
      receivedAt: now,
    );
    final smsService = SmsTrackingLocalService();
    await AppSp.setDetectTransfers(true);
    final first = await smsService.processIncomingSms(sms);
    expect(first?.type, AppConstants.typeTransfer);

    // Toggle off and re-deliver with a different ID and timestamp
    await AppSp.setDetectTransfers(false);
    final second = await smsService.processIncomingSms(
      RawSmsMessage(
        id: 'trf_ref_2',
        sender: 'AD-HDFCBK',
        body: 'INR 2,000.00 debited from A/c XX4821 towards Credit Card bill payment. Ref 44556677.',
        receivedAt: now.add(const Duration(minutes: 30)),
      ),
    );
    expect(second, isNull);
  });

  test('v3 -> v4 database migration adds sms_id, backfills tx_date_ms, and seeds processed_sms', () async {
    await AppDatabase().closeDatabase();
    final tempDir = await Directory.systemTemp.createTemp('pf_v4_mig_test');
    final dbFile = '${tempDir.path}/mig_v4.db';
    final now = DateTime(2026, 12, 20, 10, 15, 0);

    final v3 = await openDatabase(
      dbFile,
      version: 3,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE ${AppDbConstants.tableCategories} (
            ${AppDbConstants.colId} TEXT PRIMARY KEY,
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
            ${AppDbConstants.colId} TEXT PRIMARY KEY,
            ${AppDbConstants.colAmount} INTEGER NOT NULL,
            ${AppDbConstants.colType} TEXT NOT NULL,
            ${AppDbConstants.colCategoryId} TEXT,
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
        await db.execute('''
          CREATE TABLE ${AppDbConstants.tableSmsLogs} (
            ${AppDbConstants.colId} TEXT PRIMARY KEY,
            ${AppDbConstants.colSenderId} TEXT NOT NULL,
            ${AppDbConstants.colBody} TEXT NOT NULL,
            ${AppDbConstants.colReceivedAt} TEXT NOT NULL,
            ${AppDbConstants.colStatus} TEXT NOT NULL,
            ${AppDbConstants.colParsedAmount} INTEGER,
            ${AppDbConstants.colParsedMerchant} TEXT,
            ${AppDbConstants.colFailureReason} TEXT,
            ${AppDbConstants.colCreatedAt} TEXT NOT NULL
          )
        ''');
        await db.insert(AppDbConstants.tableTransactions, {
          AppDbConstants.colId: 'tx-v3-1',
          AppDbConstants.colAmount: 49900,
          AppDbConstants.colType: AppConstants.typeExpense,
          AppDbConstants.colCategoryName: 'Shopping',
          AppDbConstants.colMerchant: 'Amazon',
          AppDbConstants.colTransactionDate: now.toIso8601String(),
          AppDbConstants.colDetectionSource: AppConstants.sourceSms,
          AppDbConstants.colSmsSender: 'AD-HDFCBK',
          AppDbConstants.colOriginalSms: 'INR 499.00 debited to Amazon',
          AppDbConstants.colSmsHash: 'legacy_hash_1',
          AppDbConstants.colCreatedAt: now.toIso8601String(),
          AppDbConstants.colUpdatedAt: now.toIso8601String(),
        });
        await db.insert(AppDbConstants.tableSmsLogs, {
          AppDbConstants.colId: 'log-v3-1',
          AppDbConstants.colSenderId: 'AD-HDFCBK',
          AppDbConstants.colBody: '112233 is your OTP. Do not share.',
          AppDbConstants.colReceivedAt: now.toIso8601String(),
          AppDbConstants.colStatus: AppConstants.smsStatusIgnored,
          AppDbConstants.colCreatedAt: now.toIso8601String(),
        });
      },
    );
    await v3.close();

    AppDatabase().configureTestPath(dbFile);
    final upgraded = await AppDatabase().database;
    final txRows = await upgraded.query(AppDbConstants.tableTransactions);
    expect(txRows.length, 1);
    expect(
      txRows.first[AppDbConstants.colTxDateMs],
      now.millisecondsSinceEpoch,
    );
    final procRows = await upgraded.query(AppDbConstants.tableProcessedSms);
    // Legacy tx hash + normalized v4 tx hash + OTP log hash
    expect(procRows.length, 3);
    final normHash = SmsParserEngine.computeSmsHash(
      'AD-HDFCBK',
      'INR 499.00 debited to Amazon',
      now,
    );
    expect(
      procRows.any((r) => r[AppDbConstants.colSmsHash] == normHash),
      isTrue,
    );

    await AppDatabase().closeDatabase();
    AppDatabase().configureTestPath(inMemoryDatabasePath);
    await tempDir.delete(recursive: true);
  });

  test('midnight bank CSV row does not falsely merge with same-day manual Cash entry', () async {
    final day = DateTime(2026, 12, 21, 14, 22);
    await TransactionLocalService().insertTransaction(
      TransactionModel(
        amount: 200,
        type: AppConstants.typeExpense,
        categoryName: 'Food & Dining',
        merchant: 'Lunch Cash',
        paymentMethod: 'Cash',
        detectionSource: AppConstants.sourceManual,
        transactionDate: day,
        createdAt: day,
        updatedAt: day,
      ),
    );

    const csvMidnightBank =
        'Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes\n'
        'December 2026,21 Dec 2026,,Debit,200.00,Shopping,UPI Transfer,XX931,SBI,\n';

    final merged = await BackupLocalService().restoreBackupFromCsvWithResult(
      csvMidnightBank,
      mode: ImportMode.merge,
    );
    expect(merged.importedCount, 1);
    expect(merged.skippedCount, 0);

    final all = await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
    );
    expect(all.transactions.length, 2);
  });

  test('smart incremental scan runs full paginated scan on first run, then uses watermark', () async {
    final t1 = DateTime(2026, 12, 20, 10, 0);
    final t2 = DateTime(2026, 12, 23, 10, 0);
    final channel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: 's1',
        sender: 'AD-HDFCBK',
        body: 'INR 110.00 debited from HDFC Bank A/c XX4821 via UPI to Swiggy. Ref 123001.',
        receivedAt: t1,
      ),
      RawSmsMessage(
        id: 's2',
        sender: 'AD-HDFCBK',
        body: 'INR 220.00 debited from HDFC Bank A/c XX4821 via UPI to Zomato. Ref 123002.',
        receivedAt: t2,
      ),
    ]);

    final service = SmsTrackingLocalService(smsChannel: channel);

    // First run with no baseline must pass sinceMs: null and paginate everything
    final first = await service.scanSmsInbox(incremental: true);
    expect(channel.lastSinceMs, isNull);
    expect(first.detectedCount, 2);

    // Second run must pass watermark - 2 min and skip already-read SMS
    final second = await service.scanSmsInbox(incremental: true);
    expect(
      channel.lastSinceMs,
      t2.subtract(const Duration(minutes: 2)).millisecondsSinceEpoch,
    );
    expect(second.detectedCount, 0);
    expect(second.skippedAlreadyReadCount, 1);
  });

  test('plain 10-col CSV replace protects range, links delayed/account-digit/non-cash rows, and detects newer SMS', () async {
    const csvSample =
        'Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes\n'
        'December 2026,18 Dec 2026,10:00,Debit,150.00,Tea & Snack,Cafe,XX931,MyLocalBank,"morning"\n'
        'December 2026,20 Dec 2026,14:00,Debit,320.00,Food & Dining,Diner,XX4821,HDFC Bank,"lunch"\n';

    final imported = await BackupLocalService().restoreBackupFromCsv(
      csvSample,
      mode: ImportMode.replace,
    );
    expect(imported, 2);
    expect(AppSp.importedCsvMinMs, isNotNull);
    expect(AppSp.importedCsvMaxMs, isNotNull);

    final channel = _FakePagedSmsChannel([
      // Unknown bank label in CSV, exact account digits match inside range -> linked
      RawSmsMessage(
        id: 'r_acct',
        sender: 'AD-CANBNK',
        body: 'INR 150.00 debited from Canara Bank A/c XX931 to Cafe. Ref 910001.',
        receivedAt: DateTime(2026, 12, 18, 10, 8),
      ),
      // Delayed SMS (45 minutes later) -> linked by ±2h second pass
      RawSmsMessage(
        id: 'r_delay',
        sender: 'AD-HDFCBK',
        body: 'INR 320.00 debited from HDFC Bank A/c XX4821 to Diner. Ref 910002.',
        receivedAt: DateTime(2026, 12, 20, 14, 45),
      ),
      // Unmatched/omitted SMS inside imported plain CSV range -> safely skipped
      RawSmsMessage(
        id: 'r_omitted',
        sender: 'AD-HDFCBK',
        body: 'INR 999.00 debited from HDFC Bank A/c XX4821 to Omitted Shop. Ref 910003.',
        receivedAt: DateTime(2026, 12, 19, 12, 0),
      ),
      // Genuinely new SMS AFTER max imported timestamp -> detected
      RawSmsMessage(
        id: 'r_new',
        sender: 'AD-HDFCBK',
        body: 'INR 75.00 debited from HDFC Bank A/c XX4821 to Blinkit. Ref 910004.',
        receivedAt: DateTime(2026, 12, 21, 9, 0),
      ),
    ]);

    final scan = await SmsTrackingLocalService(
      smsChannel: channel,
    ).scanSmsInbox(scanAll: true);
    expect(scan.linkedCount, 2);
    expect(scan.detectedCount, 1);
    expect(scan.ignoredCount, 1);

    final all = await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
    );
    expect(all.transactions.length, 3);
    expect(
      all.transactions.firstWhere((t) => t.amount == 150.0).categoryName,
      'Tea & Snack',
    );
    expect(
      all.transactions.firstWhere((t) => t.amount == 320.0).categoryName,
      'Food & Dining',
    );
    expect(
      all.transactions.any((t) => t.amount == 999.0),
      isFalse,
    );
    expect(
      all.transactions.any((t) => t.amount == 75.0),
      isTrue,
    );
  });

  test('date-only non-Cash CSV row with blank Bank/Account links to same-day SMS', () async {
    const csvSample =
        'Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes,Payment Method\n'
        'December 2026,21 Dec 2026,,Debit,480.00,Groceries,Store,,,,UPI\n';

    await BackupLocalService().restoreBackupFromCsv(
      csvSample,
      mode: ImportMode.replace,
    );
    final channel = _FakePagedSmsChannel([
      RawSmsMessage(
        id: 'nc1',
        sender: 'AD-HDFCBK',
        body: 'INR 480.00 debited from HDFC Bank A/c XX4821 via UPI to Mart. Ref 920001.',
        receivedAt: DateTime(2026, 12, 21, 18, 30),
      ),
    ]);

    final scan = await SmsTrackingLocalService(
      smsChannel: channel,
    ).scanSmsInbox(scanAll: true);
    expect(scan.linkedCount, 1);
    expect(scan.detectedCount, 0);

    final tx = (await TransactionLocalService().fetchTransactions(
      filter: const TransactionFilter(datePreset: 'all'),
    )).transactions.single;
    expect(tx.categoryName, 'Groceries');
    expect(tx.smsId, 'nc1');
  });
}

class _FakePagedSmsChannel extends AndroidSmsChannel {
  final List<RawSmsMessage> allMessages;
  int pagesRequested = 0;
  int? lastSinceMs;

  _FakePagedSmsChannel(this.allMessages);

  @override
  Future<SmsPermissionStatus> checkPermission() async =>
      SmsPermissionStatus.unavailable;

  @override
  Future<bool> checkNotificationPermission() async => true;

  @override
  Future<SmsInboxPage> readInboxPage({
    int pageSize = 400,
    int offset = 0,
    int? sinceMs,
  }) async {
    pagesRequested++;
    if (offset == 0) {
      lastSinceMs = sinceMs;
    }
    final filtered = sinceMs == null
        ? allMessages
        : allMessages
              .where((m) => m.receivedAt.millisecondsSinceEpoch > sinceMs)
              .toList();
    if (offset >= filtered.length) {
      return SmsInboxPage(
        messages: const [],
        totalCount: filtered.length,
        nextOffset: offset,
        hasMore: false,
      );
    }
    // Emit 1 message per page to prove multi-page iteration works
    final nextOffset = offset + 1;
    return SmsInboxPage(
      messages: [filtered[offset]],
      totalCount: filtered.length,
      nextOffset: nextOffset,
      hasMore: nextOffset < filtered.length,
    );
  }
}
