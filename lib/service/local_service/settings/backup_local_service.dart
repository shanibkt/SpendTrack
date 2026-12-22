import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/settings/settings_state_model.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/app_sp.dart';
import '../../../util/money_math.dart';
import '../app_database.dart';
import '../local_exception.dart';
import '../seed_data.dart';

class BackupLocalService {
  static const Uuid _uuid = Uuid();
  static int _activeRestoreDepth = 0;
  static DateTime? _lastRestoreCompletedAt;

  /// True while a backup file pick/restore is active or just completed,
  /// preventing lifecycle resume listeners from racing with an import.
  static bool get isRestoringOrRecentlyRestored {
    if (_activeRestoreDepth > 0) return true;
    final last = _lastRestoreCompletedAt;
    if (last == null) return false;
    return DateTime.now().difference(last) < const Duration(seconds: 5);
  }

  static Future<T> _runGuardedRestore<T>(Future<T> Function() action) async {
    _activeRestoreDepth++;
    try {
      return await action();
    } finally {
      _activeRestoreDepth--;
      if (_activeRestoreDepth == 0) {
        _lastRestoreCompletedAt = DateTime.now();
      }
    }
  }

  static Future<void> _advanceLastScanBaseline(DateTime? latestTxDate) async {
    if (latestTxDate == null) return;
    final now = DateTime.now();
    final anchor = latestTxDate.isAfter(now) ? now : latestTxDate;
    final prev = AppSp.lastScanTime;
    if (prev == null || prev.isBefore(anchor)) {
      await AppSp.setLastScanTime(anchor);
    }
  }

  Future<Directory> _backupDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'spendtrack_backups'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<SettingsDataModel> fetchSettingsData() async {
    try {
      final db = await AppDatabase().database;
      final txCount =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${AppDbConstants.tableTransactions}',
            ),
          ) ??
          0;
      final catCount =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${AppDbConstants.tableCategories}',
            ),
          ) ??
          0;
      final budCount =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${AppDbConstants.tableBudgets}',
            ),
          ) ??
          0;

      final backups = await listBackups();

      return SettingsDataModel(
        userName: AppSp.userName,
        themeModeKey: AppSp.themeModeKey,
        currencyFormat: AppSp.currencyFormat,
        autoTrackingEnabled: AppSp.isAutoTrackingEnabled,
        hasSmsPermission: AppSp.isSmsPermissionGranted,
        scanFrequency: AppSp.scanFrequency,
        detectTransfers: AppSp.detectTransfers,
        detectRefunds: AppSp.detectRefunds,
        budgetAlertsEnabled: AppSp.budgetAlertsEnabled,
        showBalanceCard: AppSp.showBalanceCard,
        totalTransactions: txCount,
        totalCategories: catCount,
        totalBudgets: budCount,
        backups: backups,
      );
    } catch (e) {
      throw LocalException('Unable to load settings summary', cause: e);
    }
  }

  Future<List<BackupFileItem>> listBackups() async {
    try {
      final dir = await _backupDir();
      final entities = await dir.list().toList();
      final items = <BackupFileItem>[];
      for (final entity in entities) {
        if (entity is File &&
            (entity.path.endsWith('.json') || entity.path.endsWith('.csv'))) {
          final stat = await entity.stat();
          items.add(
            BackupFileItem(
              fileName: p.basename(entity.path),
              filePath: entity.path,
              createdAt: stat.modified,
              sizeBytes: stat.size,
            ),
          );
        }
      }
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<BackupFileItem> createBackup() async {
    try {
      final db = await AppDatabase().database;
      final categories = await db.query(AppDbConstants.tableCategories);
      final transactions = await db.query(AppDbConstants.tableTransactions);
      final budgets = await db.query(AppDbConstants.tableBudgets);
      final senders = await db.query(AppDbConstants.tableBankSenders);
      final accounts = await db.query(AppDbConstants.tableAccounts);
      final merchantRules = await db.query(AppDbConstants.tableMerchantRules);

      final payload = <String, Object?>{
        'app': 'SpendTrack',
        'schemaVersion': AppDbConstants.dbVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'categories': categories,
        'transactions': transactions,
        'budgets': budgets,
        'bank_senders': senders,
        'accounts': accounts,
        'merchant_rules': merchantRules,
      };

      final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);
      final dir = await _backupDir();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final file = File(p.join(dir.path, 'spendtrack_backup_$stamp.json'));
      await file.writeAsString(jsonStr);
      final stat = await file.stat();

      return BackupFileItem(
        fileName: p.basename(file.path),
        filePath: file.path,
        createdAt: stat.modified,
        sizeBytes: stat.size,
      );
    } catch (e) {
      throw LocalException('Failed to create local backup', cause: e);
    }
  }

  Future<String> buildTransactionsCsvContent() async {
    final db = await AppDatabase().database;
    final rows = await db.query(
      AppDbConstants.tableTransactions,
      orderBy: '${AppDbConstants.colTransactionDate} DESC',
    );
    final buffer = StringBuffer();
    buffer.writeln(
      'Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes',
    );
    final monthFmt = DateFormat('MMMM yyyy');
    final dateFmt = DateFormat('dd MMM yyyy');
    final timeFmt = DateFormat('HH:mm');

    for (final row in rows) {
      final txDate =
          DateTime.tryParse(
            row[AppDbConstants.colTransactionDate]?.toString() ?? '',
          ) ??
          DateTime.now();
      final month = _csvCell(monthFmt.format(txDate));
      final date = _csvCell(dateFmt.format(txDate));
      final time = _csvCell(timeFmt.format(txDate));

      final rawType =
          (row[AppDbConstants.colType]?.toString() ?? AppConstants.typeExpense)
              .toLowerCase();
      final String exportType;
      switch (rawType) {
        case AppConstants.typeIncome:
          exportType = 'Credit';
          break;
        case AppConstants.typeTransfer:
          exportType = 'Transfer';
          break;
        case AppConstants.typeRefund:
          exportType = 'Refund';
          break;
        default:
          exportType = 'Debit';
          break;
      }

      final rupees = MoneyMath.fromDbPaise(row[AppDbConstants.colAmount]);
      final amount = rupees.toStringAsFixed(2);
      final cat = _csvCell('${row[AppDbConstants.colCategoryName] ?? ''}');
      final rawMerchant = '${row[AppDbConstants.colMerchant] ?? ''}';
      final rawNotes = '${row[AppDbConstants.colNotes] ?? ''}';
      final rawCat = '${row[AppDbConstants.colCategoryName] ?? ''}';
      final exportMerchant =
          (rawMerchant == rawCat || rawMerchant == rawNotes)
          ? ''
          : rawMerchant;
      final merchant = _csvCell(exportMerchant);
      final account = _csvCell('${row[AppDbConstants.colAccountMask] ?? ''}');
      final rawBank = row[AppDbConstants.colBankName]?.toString() ?? '';
      final source = row[AppDbConstants.colDetectionSource]?.toString() ?? '';
      final exportBank = rawBank.isNotEmpty
          ? rawBank
          : (source == AppConstants.sourceManual ? 'Manual entry' : '');
      final bank = _csvCell(exportBank);
      final notes = _csvCell(rawNotes);

      buffer.writeln(
        '$month,$date,$time,$exportType,$amount,$cat,$merchant,$account,$bank,$notes',
      );
    }
    return '\uFEFF${buffer.toString()}';
  }

  Future<String> exportTransactionsCsv() async {
    try {
      final csvContent = await buildTransactionsCsvContent();
      final dir = await _backupDir();
      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final file = File(p.join(dir.path, 'spendtrack_export_$stamp.csv'));
      await file.writeAsString(csvContent);
      return file.path;
    } catch (e) {
      throw LocalException('Unable to export transactions CSV', cause: e);
    }
  }

  Future<int> restoreBackupFromFile(String filePath) {
    return _runGuardedRestore(() async {
      try {
        final file = File(filePath);
        if (!await file.exists()) {
          throw const LocalException('Backup file could not be found');
        }
        final raw = await file.readAsString();
        return await restoreBackupFromContent(raw, filePath: filePath);
      } on LocalException {
        rethrow;
      } catch (e) {
        throw LocalException('Backup restoration failed', cause: e);
      }
    });
  }

  Future<int> restoreBackupFromContent(
    String content, {
    String? filePath,
  }) {
    return _runGuardedRestore(() async {
      final cleaned = content.replaceFirst(RegExp(r'^\uFEFF'), '').trimLeft();
      if (cleaned.isEmpty) {
        throw const LocalException('Backup file is empty');
      }
      final isJson =
          (filePath != null && filePath.toLowerCase().endsWith('.json')) ||
          cleaned.startsWith('{') ||
          cleaned.startsWith('[');
      if (isJson) {
        return restoreBackupFromJson(cleaned);
      }
      return restoreBackupFromCsv(cleaned);
    });
  }

  Future<int> restoreBackupFromJson(String jsonContent) {
    return _runGuardedRestore(() async {
    try {
      final decoded = jsonDecode(jsonContent);
      final appName = decoded is Map ? decoded['app'] : null;
      if (decoded is! Map ||
          (appName != 'SpendTrack' && appName != 'PaisaFlow') ||
          decoded['transactions'] is! List) {
        throw const LocalException('Invalid SpendTrack backup file format');
      }

      final schemaVersion = (decoded['schemaVersion'] as num?)?.toInt() ?? 2;
      final isLegacyRupeeSchema = schemaVersion < 3;

      final categories = (decoded['categories'] as List? ?? [])
          .whereType<Map>()
          .map((m) => Map<String, Object?>.from(m))
          .toList();
      final transactions = (decoded['transactions'] as List)
          .whereType<Map>()
          .map((m) => Map<String, Object?>.from(m))
          .toList();
      final budgets = (decoded['budgets'] as List? ?? [])
          .whereType<Map>()
          .map((m) => Map<String, Object?>.from(m))
          .toList();
      final senders = (decoded['bank_senders'] as List? ?? [])
          .whereType<Map>()
          .map((m) => Map<String, Object?>.from(m))
          .toList();
      final accounts = (decoded['accounts'] as List? ?? [])
          .whereType<Map>()
          .map((m) => Map<String, Object?>.from(m))
          .toList();
      final merchantRules = (decoded['merchant_rules'] as List? ?? [])
          .whereType<Map>()
          .map((m) => Map<String, Object?>.from(m))
          .toList();

      int toPaiseValue(Object? raw) {
        if (raw is int && !isLegacyRupeeSchema) return raw;
        if (raw is num) {
          if (isLegacyRupeeSchema || raw is double) {
            return MoneyMath.toPaise(raw.toDouble());
          }
          return raw.toInt();
        }
        final parsed = num.tryParse(raw?.toString() ?? '');
        if (parsed == null) return 0;
        return (isLegacyRupeeSchema || raw.toString().contains('.'))
            ? MoneyMath.toPaise(parsed.toDouble())
            : parsed.round();
      }

      String ensureUuid(Object? raw) {
        final s = raw?.toString().trim() ?? '';
        return s.length > 10 ? s : _uuid.v4();
      }

      // Validate transaction rows before touching existing user database
      final nowIso = DateTime.now().toIso8601String();
      final normalizedTransactions = <Map<String, Object?>>[];
      for (final tx in transactions) {
        final rawAmt = tx[AppDbConstants.colAmount];
        final num? parsedAmt = rawAmt is num
            ? rawAmt
            : num.tryParse(rawAmt?.toString() ?? '');
        final catName =
            tx[AppDbConstants.colCategoryName]?.toString().trim() ?? 'Other';
        final rawMerchant =
            tx[AppDbConstants.colMerchant]?.toString().trim() ?? '';
        final dateStr = tx[AppDbConstants.colTransactionDate]?.toString() ?? '';
        if (parsedAmt == null ||
            parsedAmt <= 0 ||
            rawMerchant.isEmpty ||
            DateTime.tryParse(dateStr) == null) {
          throw const LocalException(
            'Backup contains invalid or corrupted transaction records',
          );
        }

        normalizedTransactions.add({
          AppDbConstants.colId: ensureUuid(tx[AppDbConstants.colId]),
          AppDbConstants.colAmount: toPaiseValue(rawAmt),
          AppDbConstants.colType:
              tx[AppDbConstants.colType]?.toString() ?? AppConstants.typeExpense,
          AppDbConstants.colCategoryId:
              tx[AppDbConstants.colCategoryId]?.toString(),
          AppDbConstants.colCategoryName: catName.isEmpty ? 'Other' : catName,
          AppDbConstants.colMerchant: rawMerchant,
          AppDbConstants.colDescription: tx[AppDbConstants.colDescription],
          AppDbConstants.colTransactionDate: dateStr,
          AppDbConstants.colAccountMask: tx[AppDbConstants.colAccountMask],
          AppDbConstants.colBankName: tx[AppDbConstants.colBankName],
          AppDbConstants.colPaymentMethod:
              tx[AppDbConstants.colPaymentMethod]?.toString() ?? 'UPI',
          AppDbConstants.colReferenceNumber:
              tx[AppDbConstants.colReferenceNumber],
          AppDbConstants.colDetectionSource:
              tx[AppDbConstants.colDetectionSource]?.toString() ??
              AppConstants.sourceManual,
          AppDbConstants.colOriginalSms: tx[AppDbConstants.colOriginalSms],
          AppDbConstants.colSmsSender: tx[AppDbConstants.colSmsSender],
          AppDbConstants.colSmsHash: tx[AppDbConstants.colSmsHash],
          AppDbConstants.colNotes: tx[AppDbConstants.colNotes],
          AppDbConstants.colCreatedAt:
              tx[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
          AppDbConstants.colUpdatedAt:
              tx[AppDbConstants.colUpdatedAt]?.toString() ?? nowIso,
        });
      }

      final db = await AppDatabase().database;
      int restoredCount = 0;

      await db.transaction((txn) async {
        await txn.delete(AppDbConstants.tableTransactions);
        await txn.delete(AppDbConstants.tableBudgets);
        await txn.delete(AppDbConstants.tableSmsLogs);
        await txn.delete(AppDbConstants.tableAccounts);
        await txn.delete(AppDbConstants.tableMerchantRules);
        final catNameToId = <String, String>{};
        if (categories.isNotEmpty) {
          await txn.delete(AppDbConstants.tableCategories);
          for (final cat in categories) {
            final newId = ensureUuid(cat[AppDbConstants.colId]);
            final name =
                cat[AppDbConstants.colName]?.toString().trim() ?? 'Other';
            catNameToId[name] = newId;
            await txn.insert(AppDbConstants.tableCategories, {
              ...cat,
              AppDbConstants.colId: newId,
              AppDbConstants.colName: name,
              AppDbConstants.colCreatedAt:
                  cat[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        } else {
          final existingCats = await txn.query(AppDbConstants.tableCategories);
          for (final cat in existingCats) {
            final name = cat[AppDbConstants.colName]?.toString();
            final id = cat[AppDbConstants.colId]?.toString();
            if (name != null && id != null) {
              catNameToId[name] = id;
            }
          }
        }

        for (final tx in normalizedTransactions) {
          final catName = tx[AppDbConstants.colCategoryName] as String;
          final existingCatId = tx[AppDbConstants.colCategoryId]?.toString();
          final resolvedCatId =
              (existingCatId != null && existingCatId.length > 10)
              ? existingCatId
              : catNameToId[catName];
          await txn.insert(AppDbConstants.tableTransactions, {
            ...tx,
            AppDbConstants.colCategoryId: resolvedCatId,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          restoredCount++;
        }

        for (final bud in budgets) {
          final catName =
              bud[AppDbConstants.colCategoryName]?.toString() ?? 'Other';
          await txn.insert(AppDbConstants.tableBudgets, {
            ...bud,
            AppDbConstants.colId: ensureUuid(bud[AppDbConstants.colId]),
            AppDbConstants.colCategoryId:
                catNameToId[catName] ?? bud[AppDbConstants.colCategoryId],
            AppDbConstants.colLimitAmount: toPaiseValue(
              bud[AppDbConstants.colLimitAmount],
            ),
            AppDbConstants.colCreatedAt:
                bud[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final s in senders) {
          await txn.insert(AppDbConstants.tableBankSenders, {
            ...s,
            AppDbConstants.colId: ensureUuid(s[AppDbConstants.colId]),
            AppDbConstants.colCreatedAt:
                s[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final acc in accounts) {
          await txn.insert(AppDbConstants.tableAccounts, {
            ...acc,
            AppDbConstants.colId: ensureUuid(acc[AppDbConstants.colId]),
            AppDbConstants.colLatestBalance: toPaiseValue(
              acc[AppDbConstants.colLatestBalance],
            ),
            AppDbConstants.colBalanceUpdatedAt:
                acc[AppDbConstants.colBalanceUpdatedAt]?.toString() ?? nowIso,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final rule in merchantRules) {
          await txn.insert(AppDbConstants.tableMerchantRules, {
            ...rule,
            AppDbConstants.colId: ensureUuid(rule[AppDbConstants.colId]),
            AppDbConstants.colUpdatedAt:
                rule[AppDbConstants.colUpdatedAt]?.toString() ?? nowIso,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });

      DateTime? latestTxDate;
      for (final tx in normalizedTransactions) {
        final parsedDate = DateTime.tryParse(
          tx[AppDbConstants.colTransactionDate]?.toString() ?? '',
        );
        if (parsedDate != null &&
            (latestTxDate == null || parsedDate.isAfter(latestTxDate))) {
          latestTxDate = parsedDate;
        }
      }
      await _advanceLastScanBaseline(latestTxDate);

      return restoredCount;
    } on LocalException {
      rethrow;
    } catch (e) {
      throw LocalException('Backup file is corrupted or unreadable', cause: e);
    }
    });
  }

  /// Restores transactions from the 10-column Budgetify/SpendTrack CSV format:
  /// `Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes`
  /// (and also supports the legacy 9-column SpendTrack export format).
  Future<int> restoreBackupFromCsv(String csvContent) {
    return _runGuardedRestore(() async {
    try {
      final rows = _parseCsvRows(csvContent);
      if (rows.length < 2) {
        throw const LocalException(
          'CSV file has no transaction rows to import',
        );
      }

      final header = rows.first
          .map((col) => col.trim().toLowerCase())
          .toList(growable: false);
      int colIndex(String name) => header.indexOf(name);

      final idxDate = colIndex('date');
      final idxTime = colIndex('time');
      final idxType = colIndex('type');
      final idxAmount = colIndex('amount');
      final idxCategory = colIndex('category');
      final idxMerchant = colIndex('merchant');
      final idxAccount = colIndex('account');
      final idxBank = colIndex('bank');
      final idxNotes = colIndex('notes');
      final idxMethod = colIndex('payment method');
      final idxSource = colIndex('source');
      final idxRef = colIndex('reference');

      if (idxDate == -1 || idxType == -1 || idxAmount == -1) {
        throw const LocalException(
          'Unsupported CSV header. Expected Date, Type, and Amount columns.',
        );
      }

      final isLegacy9Col = idxMethod != -1 && idxBank == -1;
      String cell(List<String> row, int idx) =>
          (idx >= 0 && idx < row.length) ? row[idx].trim() : '';

      final parsedRows = <_CsvParsedTx>[];
      final referencedCategories = <String>{};

      for (int i = 1; i < rows.length; i++) {
        final row = rows[i];
        if (row.every((c) => c.trim().isEmpty)) continue;

        final rawDate = cell(row, idxDate);
        final rawTime = cell(row, idxTime);
        final txDate = _parseCsvDateTime(rawDate, rawTime);
        if (txDate == null) {
          throw LocalException(
            'Invalid date/time at CSV row ${i + 1}: "$rawDate $rawTime"',
          );
        }

        final rawType = cell(row, idxType);
        final txType = _mapCsvType(rawType);
        if (txType == null) {
          throw LocalException(
            'Invalid transaction type at CSV row ${i + 1}: "$rawType"',
          );
        }

        final rawAmt = cell(
          row,
          idxAmount,
        ).replaceAll(',', '').replaceAll('₹', '').trim();
        final parsedAmt = double.tryParse(rawAmt);
        if (parsedAmt == null || parsedAmt <= 0) {
          throw LocalException(
            'Invalid amount at CSV row ${i + 1}: "${cell(row, idxAmount)}"',
          );
        }

        final amountPaise = isLegacy9Col && !rawAmt.contains('.')
            ? parsedAmt.round()
            : MoneyMath.toPaise(parsedAmt);

        final rawCat = cell(row, idxCategory);
        final catName = rawCat.isEmpty ? 'Other' : rawCat;
        referencedCategories.add(catName);

        final rawMerchant = cell(row, idxMerchant);
        final rawNotes = cell(row, idxNotes);
        final notes = rawNotes.isEmpty ? null : rawNotes;
        final merchant = rawMerchant.isNotEmpty
            ? rawMerchant
            : (notes ?? catName);

        final rawAccount = cell(row, idxAccount);
        final accountMask = rawAccount.isEmpty ? null : rawAccount;

        final rawBank = cell(row, idxBank);
        final rawMethod = cell(row, idxMethod);
        final rawSource = cell(row, idxSource);
        final rawRef = cell(row, idxRef);

        final bool isManualBank =
            rawBank.isEmpty || rawBank.toLowerCase() == 'manual entry';
        final String? bankName = isManualBank ? null : rawBank;
        final String detectionSource;
        if (rawSource.isNotEmpty) {
          detectionSource = rawSource.toLowerCase() == AppConstants.sourceSms
              ? AppConstants.sourceSms
              : AppConstants.sourceManual;
        } else {
          detectionSource = isManualBank
              ? AppConstants.sourceManual
              : AppConstants.sourceSms;
        }

        final String paymentMethod;
        if (rawMethod.isNotEmpty) {
          paymentMethod = rawMethod;
        } else if (isManualBank && accountMask == null) {
          paymentMethod = 'Cash';
        } else {
          paymentMethod = 'UPI';
        }

        parsedRows.add(
          _CsvParsedTx(
            amountPaise: amountPaise,
            type: txType,
            categoryName: catName,
            merchant: merchant,
            transactionDate: txDate,
            accountMask: accountMask,
            bankName: bankName,
            paymentMethod: paymentMethod,
            referenceNumber: rawRef.isEmpty ? null : rawRef,
            detectionSource: detectionSource,
            notes: notes,
          ),
        );
      }

      if (parsedRows.isEmpty) {
        throw const LocalException(
          'CSV file has no valid transaction rows to import',
        );
      }

      final db = await AppDatabase().database;
      final now = DateTime.now();
      final nowIso = now.toIso8601String();
      int importedCount = 0;

      await db.transaction((txn) async {
        await txn.delete(AppDbConstants.tableTransactions);
        await txn.delete(AppDbConstants.tableBudgets);
        await txn.delete(AppDbConstants.tableSmsLogs);
        await txn.delete(AppDbConstants.tableAccounts);
        await txn.delete(AppDbConstants.tableMerchantRules);

        await SeedData.seedDefaultCategoriesAndSenders(txn);

        final existingCats = await txn.query(AppDbConstants.tableCategories);
        final catByLowerName = <String, ({String id, String name})>{};
        int maxSortOrder = 0;
        for (final row in existingCats) {
          final id = row[AppDbConstants.colId]?.toString();
          final name = row[AppDbConstants.colName]?.toString();
          final sortOrder = (row[AppDbConstants.colSortOrder] as num?)?.toInt() ?? 0;
          if (sortOrder > maxSortOrder) maxSortOrder = sortOrder;
          if (id != null && name != null) {
            catByLowerName[name.toLowerCase()] = (id: id, name: name);
          }
        }

        for (final rawCatName in referencedCategories) {
          final key = rawCatName.toLowerCase();
          if (!catByLowerName.containsKey(key)) {
            maxSortOrder++;
            final meta = _categoryMetaForCsvName(rawCatName);
            final newCat = CategoryModel(
              id: _uuid.v4(),
              name: rawCatName,
              iconKey: meta.iconKey,
              colorHex: meta.colorHex,
              isDefault: false,
              sortOrder: maxSortOrder,
              createdAt: now,
            );
            final map = newCat.toMap();
            await txn.insert(
              AppDbConstants.tableCategories,
              map,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            catByLowerName[key] = (
              id: map[AppDbConstants.colId] as String,
              name: rawCatName,
            );
          }
        }

        final batch = txn.batch();
        for (final item in parsedRows) {
          final catEntry = catByLowerName[item.categoryName.toLowerCase()];
          final resolvedCatName = catEntry?.name ?? item.categoryName;
          final resolvedCatId = catEntry?.id;
          batch.insert(AppDbConstants.tableTransactions, {
            AppDbConstants.colId: _uuid.v4(),
            AppDbConstants.colAmount: item.amountPaise,
            AppDbConstants.colType: item.type,
            AppDbConstants.colCategoryId: resolvedCatId,
            AppDbConstants.colCategoryName: resolvedCatName,
            AppDbConstants.colMerchant: item.merchant,
            AppDbConstants.colDescription: null,
            AppDbConstants.colTransactionDate:
                item.transactionDate.toIso8601String(),
            AppDbConstants.colAccountMask: item.accountMask,
            AppDbConstants.colBankName: item.bankName,
            AppDbConstants.colPaymentMethod: item.paymentMethod,
            AppDbConstants.colReferenceNumber: item.referenceNumber,
            AppDbConstants.colDetectionSource: item.detectionSource,
            AppDbConstants.colOriginalSms: null,
            AppDbConstants.colSmsSender: null,
            AppDbConstants.colSmsHash: null,
            AppDbConstants.colNotes: item.notes,
            AppDbConstants.colCreatedAt: nowIso,
            AppDbConstants.colUpdatedAt: nowIso,
          });
          importedCount++;
        }
        await batch.commit(noResult: true);
      });

      DateTime? latestTxDate;
      for (final item in parsedRows) {
        if (latestTxDate == null || item.transactionDate.isAfter(latestTxDate)) {
          latestTxDate = item.transactionDate;
        }
      }
      await _advanceLastScanBaseline(latestTxDate);

      return importedCount;
    } on LocalException {
      rethrow;
    } catch (e) {
      throw LocalException('CSV file could not be imported', cause: e);
    }
    });
  }

  List<List<String>> _parseCsvRows(String raw) {
    final content = raw.replaceFirst(RegExp(r'^\uFEFF'), '');
    final rows = <List<String>>[];
    var currentRow = <String>[];
    final currentField = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < content.length; i++) {
      final ch = content[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < content.length && content[i + 1] == '"') {
            currentField.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          currentRow.add(currentField.toString());
          currentField.clear();
        } else if (ch == '\r') {
          if (i + 1 < content.length && content[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentField.toString());
          currentField.clear();
          rows.add(currentRow);
          currentRow = <String>[];
        } else if (ch == '\n') {
          currentRow.add(currentField.toString());
          currentField.clear();
          rows.add(currentRow);
          currentRow = <String>[];
        } else {
          currentField.write(ch);
        }
      }
    }

    if (currentField.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentField.toString());
      rows.add(currentRow);
    }

    return rows;
  }

  DateTime? _parseCsvDateTime(String dateStr, String timeStr) {
    final trimmedDate = dateStr.trim();
    if (trimmedDate.isEmpty) return null;

    final isoAttempt = DateTime.tryParse(trimmedDate);
    if (isoAttempt != null && timeStr.trim().isEmpty) {
      return isoAttempt;
    }

    final trimmedTime = timeStr.trim();
    if (trimmedTime.isNotEmpty) {
      final combined = '$trimmedDate $trimmedTime';
      for (final pattern in const [
        'dd MMM yyyy HH:mm',
        'd MMM yyyy HH:mm',
        'dd MMM yyyy HH:mm:ss',
        'dd MMM yyyy hh:mm a',
        'yyyy-MM-dd HH:mm',
        'yyyy-MM-dd HH:mm:ss',
        'dd/MM/yyyy HH:mm',
        'dd-MM-yyyy HH:mm',
      ]) {
        try {
          return DateFormat(pattern, 'en_US').parseStrict(combined);
        } catch (_) {}
      }
    }

    if (isoAttempt != null) return isoAttempt;
    for (final pattern in const [
      'dd MMM yyyy',
      'd MMM yyyy',
      'yyyy-MM-dd',
      'dd/MM/yyyy',
      'dd-MM-yyyy',
    ]) {
      try {
        return DateFormat(pattern, 'en_US').parseStrict(trimmedDate);
      } catch (_) {}
    }
    return null;
  }

  String? _mapCsvType(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'debit':
      case 'expense':
        return AppConstants.typeExpense;
      case 'credit':
      case 'income':
        return AppConstants.typeIncome;
      case 'transfer':
        return AppConstants.typeTransfer;
      case 'refund':
        return AppConstants.typeRefund;
      default:
        return null;
    }
  }

  ({String iconKey, String colorHex}) _categoryMetaForCsvName(String name) {
    switch (name.trim().toLowerCase()) {
      case 'tea & snack':
        return (iconKey: 'food', colorHex: '#D97706');
      case 'drinks':
        return (iconKey: 'food', colorHex: '#EC4899');
      case 'petrol':
        return (iconKey: 'fuel', colorHex: '#EA580C');
      case 'transfer':
        return (iconKey: 'transfer', colorHex: '#8B5CF6');
      case 'health & medical':
        return (iconKey: 'healthcare', colorHex: '#EF4444');
      case 'cash conversion':
        return (iconKey: 'income', colorHex: '#10B981');
      default:
        return (iconKey: 'other', colorHex: '#4C7DFF');
    }
  }

  String _csvCell(String value) {
    // Prevent CSV formula injection when opened in spreadsheet software
    var safe = value;
    if (safe.isNotEmpty &&
        const ['=', '+', '-', '@', '\t', '\r'].contains(safe[0])) {
      safe = "'$safe";
    }
    final needsQuotes =
        safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r');
    if (!needsQuotes) return safe;
    final escaped = safe.replaceAll('"', '""');
    return '"$escaped"';
  }

  Future<void> shareBackupFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw const LocalException('File to share does not exist');
      }
      await Share.shareXFiles([XFile(filePath)], text: 'SpendTrack Export / Backup');
    } catch (e) {
      if (e is LocalException) rethrow;
      throw LocalException('Failed to share file', cause: e);
    }
  }

  Future<int> pickAndRestoreBackup() {
    return _runGuardedRestore(() async {
      try {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.any,
        );
        if (result == null || result.files.isEmpty) {
          return 0; // User canceled
        }
        final picked = result.files.single;
        if (picked.path != null) {
          return await restoreBackupFromFile(picked.path!);
        }
        if (picked.bytes != null) {
          return await restoreBackupFromContent(
            utf8.decode(picked.bytes!),
            filePath: picked.name,
          );
        }
        return 0;
      } on LocalException {
        rethrow;
      } catch (e) {
        throw LocalException('Failed to pick or restore backup file', cause: e);
      }
    });
  }
}

class _CsvParsedTx {
  final int amountPaise;
  final String type;
  final String categoryName;
  final String merchant;
  final DateTime transactionDate;
  final String? accountMask;
  final String? bankName;
  final String paymentMethod;
  final String? referenceNumber;
  final String detectionSource;
  final String? notes;

  const _CsvParsedTx({
    required this.amountPaise,
    required this.type,
    required this.categoryName,
    required this.merchant,
    required this.transactionDate,
    this.accountMask,
    this.bankName,
    required this.paymentMethod,
    this.referenceNumber,
    required this.detectionSource,
    this.notes,
  });
}
