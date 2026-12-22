import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../util/app_db_constants.dart';
import '../../util/money_math.dart';
import 'seed_data.dart';

/// Singleton SQLite database manager for SpendTrack.
class AppDatabase {
  AppDatabase._internal();
  static final AppDatabase _instance = AppDatabase._internal();
  factory AppDatabase() => _instance;

  Database? _db;
  Future<Database>? _openingFuture;
  String? _overridePath;

  /// Optional test hook to use an isolated database path or `:memory:`.
  void configureTestPath(String? path) {
    _overridePath = path;
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }
    _openingFuture ??= _open().whenComplete(() {
      _openingFuture = null;
    });
    return _openingFuture!;
  }

  Future<void> closeDatabase() async {
    _openingFuture = null;
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }

  Future<Database> _open() async {
    final path =
        _overridePath ?? join(await getDatabasesPath(), AppDbConstants.dbName);
    final db = await openDatabase(
      path,
      version: AppDbConstants.dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    _db = db;
    return db;
  }

  Future<void> _createV3Tables(DatabaseExecutor db) async {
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
      CREATE INDEX IF NOT EXISTS idx_tx_date
      ON ${AppDbConstants.tableTransactions}(${AppDbConstants.colTransactionDate} DESC)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_tx_type_cat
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
  }

  Future<void> _onCreate(Database db, int version) async {
    await _createV3Tables(db);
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
    if (oldVersion < 3) {
      const uuid = Uuid();

      Future<bool> tableExists(String name) async {
        final rows = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name = ?",
          [name],
        );
        return rows.isNotEmpty;
      }

      final allTables = [
        AppDbConstants.tableCategories,
        AppDbConstants.tableTransactions,
        AppDbConstants.tableBudgets,
        AppDbConstants.tableSmsLogs,
        AppDbConstants.tableBankSenders,
        AppDbConstants.tableAccounts,
        AppDbConstants.tableMerchantRules,
      ];

      final existingOld = <String>{};
      for (final table in allTables) {
        if (await tableExists(table)) {
          await db.execute('DROP TABLE IF EXISTS ${table}_old');
          await db.execute('ALTER TABLE $table RENAME TO ${table}_old');
          existingOld.add(table);
        }
      }

      await db.execute('DROP INDEX IF EXISTS idx_tx_date');
      await db.execute('DROP INDEX IF EXISTS idx_tx_type_cat');
      await _createV3Tables(db);

      final catIdMap = <String, String>{};
      final catNameToId = <String, String>{};

      if (existingOld.contains(AppDbConstants.tableCategories)) {
        final rows = await db.query('${AppDbConstants.tableCategories}_old');
        for (final r in rows) {
          final oldId = r[AppDbConstants.colId]?.toString();
          final newId = (oldId != null && oldId.length > 10)
              ? oldId
              : uuid.v4();
          final name = r[AppDbConstants.colName]?.toString() ?? 'Other';
          if (oldId != null) catIdMap[oldId] = newId;
          catNameToId[name] = newId;
          await db.insert(AppDbConstants.tableCategories, {
            AppDbConstants.colId: newId,
            AppDbConstants.colName: name,
            AppDbConstants.colIconCode:
                r[AppDbConstants.colIconCode]?.toString() ?? 'other',
            AppDbConstants.colColorHex:
                r[AppDbConstants.colColorHex]?.toString() ?? '#8791A3',
            AppDbConstants.colIsDefault:
                (r[AppDbConstants.colIsDefault] as num?)?.toInt() ?? 0,
            AppDbConstants.colSortOrder:
                (r[AppDbConstants.colSortOrder] as num?)?.toInt() ?? 0,
            AppDbConstants.colCreatedAt:
                r[AppDbConstants.colCreatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      await SeedData.seedDefaultCategoriesAndSenders(db);
      final seededCats = await db.query(AppDbConstants.tableCategories);
      for (final c in seededCats) {
        final name = c[AppDbConstants.colName]?.toString();
        final id = c[AppDbConstants.colId]?.toString();
        if (name != null && id != null) {
          catNameToId[name] = id;
        }
      }

      int legacyRupeesToPaise(Object? val) {
        if (val == null) return 0;
        if (val is num) return MoneyMath.toPaise(val.toDouble());
        return MoneyMath.toPaise(double.tryParse(val.toString()) ?? 0);
      }

      if (existingOld.contains(AppDbConstants.tableTransactions)) {
        final rows = await db.query('${AppDbConstants.tableTransactions}_old');
        for (final r in rows) {
          final oldCatId = r[AppDbConstants.colCategoryId]?.toString();
          final catName =
              r[AppDbConstants.colCategoryName]?.toString() ?? 'Other';
          final newCatId =
              (oldCatId != null ? catIdMap[oldCatId] : null) ??
              catNameToId[catName];
          await db.insert(AppDbConstants.tableTransactions, {
            AppDbConstants.colId: uuid.v4(),
            AppDbConstants.colAmount: legacyRupeesToPaise(
              r[AppDbConstants.colAmount],
            ),
            AppDbConstants.colType:
                r[AppDbConstants.colType]?.toString() ?? 'expense',
            AppDbConstants.colCategoryId: newCatId,
            AppDbConstants.colCategoryName: catName,
            AppDbConstants.colMerchant:
                r[AppDbConstants.colMerchant]?.toString() ?? catName,
            AppDbConstants.colDescription: r[AppDbConstants.colDescription],
            AppDbConstants.colTransactionDate:
                r[AppDbConstants.colTransactionDate]?.toString() ??
                DateTime.now().toIso8601String(),
            AppDbConstants.colAccountMask: r[AppDbConstants.colAccountMask],
            AppDbConstants.colBankName: r[AppDbConstants.colBankName],
            AppDbConstants.colPaymentMethod:
                r[AppDbConstants.colPaymentMethod]?.toString() ?? 'UPI',
            AppDbConstants.colReferenceNumber:
                r[AppDbConstants.colReferenceNumber],
            AppDbConstants.colDetectionSource:
                r[AppDbConstants.colDetectionSource]?.toString() ?? 'manual',
            AppDbConstants.colOriginalSms: r[AppDbConstants.colOriginalSms],
            AppDbConstants.colSmsSender: r[AppDbConstants.colSmsSender],
            AppDbConstants.colSmsHash: r[AppDbConstants.colSmsHash],
            AppDbConstants.colNotes: r[AppDbConstants.colNotes],
            AppDbConstants.colCreatedAt:
                r[AppDbConstants.colCreatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
            AppDbConstants.colUpdatedAt:
                r[AppDbConstants.colUpdatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      if (existingOld.contains(AppDbConstants.tableBudgets)) {
        final rows = await db.query('${AppDbConstants.tableBudgets}_old');
        for (final r in rows) {
          final oldCatId = r[AppDbConstants.colCategoryId]?.toString();
          final catName =
              r[AppDbConstants.colCategoryName]?.toString() ?? 'Other';
          final newCatId =
              (oldCatId != null ? catIdMap[oldCatId] : null) ??
              catNameToId[catName];
          await db.insert(AppDbConstants.tableBudgets, {
            AppDbConstants.colId: uuid.v4(),
            AppDbConstants.colCategoryId: newCatId,
            AppDbConstants.colCategoryName: catName,
            AppDbConstants.colLimitAmount: legacyRupeesToPaise(
              r[AppDbConstants.colLimitAmount],
            ),
            AppDbConstants.colMonthKey:
                r[AppDbConstants.colMonthKey]?.toString() ?? '',
            AppDbConstants.colAlertThreshold:
                (r[AppDbConstants.colAlertThreshold] as num?)?.toDouble() ??
                0.8,
            AppDbConstants.colCreatedAt:
                r[AppDbConstants.colCreatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      if (existingOld.contains(AppDbConstants.tableSmsLogs)) {
        final rows = await db.query('${AppDbConstants.tableSmsLogs}_old');
        for (final r in rows) {
          final parsedAmt = r[AppDbConstants.colParsedAmount];
          await db.insert(AppDbConstants.tableSmsLogs, {
            AppDbConstants.colId: uuid.v4(),
            AppDbConstants.colSenderId:
                r[AppDbConstants.colSenderId]?.toString() ?? '',
            AppDbConstants.colBody: r[AppDbConstants.colBody]?.toString() ?? '',
            AppDbConstants.colReceivedAt:
                r[AppDbConstants.colReceivedAt]?.toString() ??
                DateTime.now().toIso8601String(),
            AppDbConstants.colStatus:
                r[AppDbConstants.colStatus]?.toString() ?? 'ignored',
            AppDbConstants.colParsedAmount: parsedAmt != null
                ? legacyRupeesToPaise(parsedAmt)
                : null,
            AppDbConstants.colParsedMerchant:
                r[AppDbConstants.colParsedMerchant],
            AppDbConstants.colFailureReason: r[AppDbConstants.colFailureReason],
            AppDbConstants.colCreatedAt:
                r[AppDbConstants.colCreatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      if (existingOld.contains(AppDbConstants.tableBankSenders)) {
        final rows = await db.query('${AppDbConstants.tableBankSenders}_old');
        for (final r in rows) {
          await db.insert(AppDbConstants.tableBankSenders, {
            AppDbConstants.colId: uuid.v4(),
            AppDbConstants.colSenderCode:
                r[AppDbConstants.colSenderCode]?.toString() ?? '',
            AppDbConstants.colBankName:
                r[AppDbConstants.colBankName]?.toString() ?? '',
            AppDbConstants.colIsEnabled:
                (r[AppDbConstants.colIsEnabled] as num?)?.toInt() ?? 1,
            AppDbConstants.colCreatedAt:
                r[AppDbConstants.colCreatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      if (existingOld.contains(AppDbConstants.tableAccounts)) {
        final rows = await db.query('${AppDbConstants.tableAccounts}_old');
        for (final r in rows) {
          await db.insert(AppDbConstants.tableAccounts, {
            AppDbConstants.colId: uuid.v4(),
            AppDbConstants.colAccountMask:
                r[AppDbConstants.colAccountMask]?.toString() ?? '',
            AppDbConstants.colBankName: r[AppDbConstants.colBankName],
            AppDbConstants.colLatestBalance: legacyRupeesToPaise(
              r[AppDbConstants.colLatestBalance],
            ),
            AppDbConstants.colBalanceUpdatedAt:
                r[AppDbConstants.colBalanceUpdatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      if (existingOld.contains(AppDbConstants.tableMerchantRules)) {
        final rows = await db.query('${AppDbConstants.tableMerchantRules}_old');
        for (final r in rows) {
          await db.insert(AppDbConstants.tableMerchantRules, {
            AppDbConstants.colId: uuid.v4(),
            AppDbConstants.colMerchantPattern:
                r[AppDbConstants.colMerchantPattern]?.toString() ?? '',
            AppDbConstants.colCategoryName:
                r[AppDbConstants.colCategoryName]?.toString() ?? 'Other',
            AppDbConstants.colUpdatedAt:
                r[AppDbConstants.colUpdatedAt]?.toString() ??
                DateTime.now().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }

      for (final table in existingOld) {
        await db.execute('DROP TABLE IF EXISTS ${table}_old');
      }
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
