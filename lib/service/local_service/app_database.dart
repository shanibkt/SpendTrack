import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../../util/app_db_constants.dart';
import 'seed_data.dart';

/// Singleton SQLite database manager for SpendTrack.
class AppDatabase {
  AppDatabase._internal();
  static final AppDatabase _instance = AppDatabase._internal();
  factory AppDatabase() => _instance;

  Database? _db;
  String? _overridePath;

  /// Optional test hook to use an isolated database path or `:memory:`.
  void configureTestPath(String? path) {
    _overridePath = path;
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }
    _db = await _open();
    return _db!;
  }

  Future<void> closeDatabase() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }

  Future<Database> _open() async {
    final path =
        _overridePath ?? join(await getDatabasesPath(), AppDbConstants.dbName);
    return openDatabase(
      path,
      version: AppDbConstants.dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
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
      CREATE INDEX idx_tx_date
      ON ${AppDbConstants.tableTransactions}(${AppDbConstants.colTransactionDate} DESC)
    ''');

    await db.execute('''
      CREATE INDEX idx_tx_type_cat
      ON ${AppDbConstants.tableTransactions}(${AppDbConstants.colType}, ${AppDbConstants.colCategoryName})
    ''');

    await db.execute('''
      CREATE TABLE ${AppDbConstants.tableBudgets} (
        ${AppDbConstants.colId} TEXT PRIMARY KEY,
        ${AppDbConstants.colCategoryId} TEXT,
        ${AppDbConstants.colCategoryName} TEXT NOT NULL,
        ${AppDbConstants.colLimitAmount} INTEGER NOT NULL,
        ${AppDbConstants.colMonthKey} TEXT NOT NULL,
        ${AppDbConstants.colAlertThreshold} REAL NOT NULL DEFAULT 0.8,
        ${AppDbConstants.colCreatedAt} TEXT NOT NULL,
        UNIQUE(${AppDbConstants.colCategoryName}, ${AppDbConstants.colMonthKey})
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

    await db.execute('''
      CREATE TABLE ${AppDbConstants.tableBankSenders} (
        ${AppDbConstants.colId} TEXT PRIMARY KEY,
        ${AppDbConstants.colSenderCode} TEXT NOT NULL UNIQUE,
        ${AppDbConstants.colBankName} TEXT NOT NULL,
        ${AppDbConstants.colIsEnabled} INTEGER NOT NULL DEFAULT 1,
        ${AppDbConstants.colCreatedAt} TEXT NOT NULL
      )
    ''');


    await _createV2Tables(db);
    await SeedData.seedDefaultCategoriesAndSenders(db);
  }

  Future<void> _createV2Tables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${AppDbConstants.tableAccounts} (
        ${AppDbConstants.colId} TEXT PRIMARY KEY,
        ${AppDbConstants.colAccountMask} TEXT NOT NULL UNIQUE,
        ${AppDbConstants.colBankName} TEXT,
        ${AppDbConstants.colLatestBalance} INTEGER NOT NULL,
        ${AppDbConstants.colBalanceUpdatedAt} TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ${AppDbConstants.tableMerchantRules} (
        ${AppDbConstants.colId} TEXT PRIMARY KEY,
        ${AppDbConstants.colMerchantPattern} TEXT NOT NULL UNIQUE,
        ${AppDbConstants.colCategoryName} TEXT NOT NULL,
        ${AppDbConstants.colUpdatedAt} TEXT NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Drop all tables and recreate to enforce new schema (TEXT UUID, INTEGER amounts)
    // In a real production environment with user data, a data migration script would be used.
    // Given the major schema rewrite, we are recreating.
    if (oldVersion < 3) {
      await db.execute('DROP TABLE IF EXISTS ${AppDbConstants.tableCategories}');
      await db.execute('DROP TABLE IF EXISTS ${AppDbConstants.tableTransactions}');
      await db.execute('DROP TABLE IF EXISTS ${AppDbConstants.tableBudgets}');
      await db.execute('DROP TABLE IF EXISTS ${AppDbConstants.tableSmsLogs}');
      await db.execute('DROP TABLE IF EXISTS ${AppDbConstants.tableBankSenders}');
      await db.execute('DROP TABLE IF EXISTS ${AppDbConstants.tableAccounts}');
      await db.execute('DROP TABLE IF EXISTS ${AppDbConstants.tableMerchantRules}');
      await _onCreate(db, newVersion);
    }
  }

  /// Clears all user financial records and re-seeds default categories & bank senders.
  Future<void> resetAllUserData({bool reseedSampleData = false}) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(AppDbConstants.tableTransactions);
      await txn.delete(AppDbConstants.tableBudgets);
      await txn.delete(AppDbConstants.tableSmsLogs);
      await txn.delete(AppDbConstants.tableAccounts);
      await txn.delete(AppDbConstants.tableMerchantRules);
      await txn.delete(AppDbConstants.tableCategories);
      await txn.delete(AppDbConstants.tableBankSenders);
      if (reseedSampleData) {
        await SeedData.seedInitialData(txn);
      } else {
        await SeedData.seedDefaultCategoriesAndSenders(txn);
      }
    });
  }
}
