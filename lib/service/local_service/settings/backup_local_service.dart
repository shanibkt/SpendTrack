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
import '../sms/sms_parser_engine.dart';

enum ImportMode { merge, replace }

class BackupImportResult {
  final int importedCount;
  final int skippedCount;
  final ImportMode mode;

  const BackupImportResult({
    required this.importedCount,
    required this.skippedCount,
    required this.mode,
  });
}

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

  static Future<void> _setLastScanBaseline(
    DateTime? latestTxDate, {
    required bool forceReset,
  }) async {
    if (latestTxDate == null) return;
    final now = DateTime.now();
    final anchor = latestTxDate.isAfter(now) ? now : latestTxDate;
    if (forceReset) {
      await AppSp.setLastScanTime(anchor);
      await AppSp.setSmsWatermarkTime(anchor);
      return;
    }
    final prev = AppSp.lastScanTime;
    if (prev == null || prev.isBefore(anchor)) {
      await AppSp.setLastScanTime(anchor);
    }
    final prevWatermark = AppSp.smsWatermarkTime;
    if (prevWatermark == null || prevWatermark.isBefore(anchor)) {
      await AppSp.setSmsWatermarkTime(anchor);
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
      final smsLogs = await db.query(AppDbConstants.tableSmsLogs);
      final processedSms = await db.query(AppDbConstants.tableProcessedSms);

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
        'sms_logs': smsLogs,
        'processed_sms': processedSms,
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
      'Month,Date,Time,Type,Amount,Category,Merchant,Account,Bank,Notes,Reference,Payment Method,Source,SmsId,SmsHash,TimestampMs',
    );
    final monthFmt = DateFormat('MMMM yyyy');
    final dateFmt = DateFormat('dd MMM yyyy');
    final timeFmt = DateFormat('HH:mm');

    for (final row in rows) {
      final rawDateMs = row[AppDbConstants.colTxDateMs];
      final txDate = (rawDateMs is num)
          ? DateTime.fromMillisecondsSinceEpoch(rawDateMs.toInt())
          : (DateTime.tryParse(
                  row[AppDbConstants.colTransactionDate]?.toString() ?? '',
                ) ??
                DateTime.now());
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
      final merchant = _csvCell(rawMerchant);
      final account = _csvCell('${row[AppDbConstants.colAccountMask] ?? ''}');
      final rawBank = row[AppDbConstants.colBankName]?.toString() ?? '';
      final source = row[AppDbConstants.colDetectionSource]?.toString() ?? '';
      final exportBank = rawBank.isNotEmpty
          ? rawBank
          : (source == AppConstants.sourceManual ? 'Manual entry' : '');
      final bank = _csvCell(exportBank);
      final notes = _csvCell(rawNotes);
      final reference = _csvCell(
        '${row[AppDbConstants.colReferenceNumber] ?? ''}',
      );
      final paymentMethod = _csvCell(
        '${row[AppDbConstants.colPaymentMethod] ?? ''}',
      );
      final exportSource = _csvCell(source);
      final smsId = _csvCell('${row[AppDbConstants.colSmsId] ?? ''}');
      final smsHash = _csvCell('${row[AppDbConstants.colSmsHash] ?? ''}');
      final timestampMs = txDate.millisecondsSinceEpoch.toString();

      buffer.writeln(
        '$month,$date,$time,$exportType,$amount,$cat,$merchant,$account,$bank,$notes,$reference,$paymentMethod,$exportSource,$smsId,$smsHash,$timestampMs',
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

  Future<int> restoreBackupFromFile(
    String filePath, {
    ImportMode mode = ImportMode.merge,
  }) async {
    final result = await restoreBackupFromFileWithResult(filePath, mode: mode);
    return result.importedCount;
  }

  Future<BackupImportResult> restoreBackupFromFileWithResult(
    String filePath, {
    ImportMode mode = ImportMode.merge,
  }) {
    return _runGuardedRestore(() async {
      try {
        final file = File(filePath);
        if (!await file.exists()) {
          throw const LocalException('Backup file could not be found');
        }
        final raw = await file.readAsString();
        return await restoreBackupFromContentWithResult(
          raw,
          filePath: filePath,
          mode: mode,
        );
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
    ImportMode mode = ImportMode.merge,
  }) async {
    final result = await restoreBackupFromContentWithResult(
      content,
      filePath: filePath,
      mode: mode,
    );
    return result.importedCount;
  }

  Future<BackupImportResult> restoreBackupFromContentWithResult(
    String content, {
    String? filePath,
    ImportMode mode = ImportMode.merge,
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
        return restoreBackupFromJsonWithResult(cleaned, mode: mode);
      }
      return restoreBackupFromCsvWithResult(cleaned, mode: mode);
    });
  }

  Future<int> restoreBackupFromJson(
    String jsonContent, {
    ImportMode mode = ImportMode.merge,
  }) async {
    final result = await restoreBackupFromJsonWithResult(
      jsonContent,
      mode: mode,
    );
    return result.importedCount;
  }

  Future<BackupImportResult> restoreBackupFromJsonWithResult(
    String jsonContent, {
    ImportMode mode = ImportMode.merge,
  }) {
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
        final hasSmsLogs = decoded.containsKey('sms_logs');
        final smsLogs = (decoded['sms_logs'] as List? ?? [])
            .whereType<Map>()
            .map((m) => Map<String, Object?>.from(m))
            .toList();
        final hasProcessedSms = decoded.containsKey('processed_sms');
        final processedSmsRows = (decoded['processed_sms'] as List? ?? [])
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
          final dateStr =
              tx[AppDbConstants.colTransactionDate]?.toString() ?? '';
          final rawDateMs = tx[AppDbConstants.colTxDateMs];
          final parsedDate = (rawDateMs is num)
              ? DateTime.fromMillisecondsSinceEpoch(rawDateMs.toInt())
              : DateTime.tryParse(dateStr);
          if (parsedAmt == null ||
              parsedAmt <= 0 ||
              rawMerchant.isEmpty ||
              parsedDate == null) {
            throw const LocalException(
              'Backup contains invalid or corrupted transaction records',
            );
          }

          final smsId = _nonEmptyOrNull(tx[AppDbConstants.colSmsId]);
          final smsHash = _nonEmptyOrNull(tx[AppDbConstants.colSmsHash]);
          final refNo = _nonEmptyOrNull(tx[AppDbConstants.colReferenceNumber]);

          normalizedTransactions.add({
            AppDbConstants.colId: ensureUuid(tx[AppDbConstants.colId]),
            AppDbConstants.colAmount: toPaiseValue(rawAmt),
            AppDbConstants.colType:
                tx[AppDbConstants.colType]?.toString() ??
                AppConstants.typeExpense,
            AppDbConstants.colCategoryId:
                tx[AppDbConstants.colCategoryId]?.toString(),
            AppDbConstants.colCategoryName: catName.isEmpty ? 'Other' : catName,
            AppDbConstants.colMerchant: rawMerchant,
            AppDbConstants.colDescription: tx[AppDbConstants.colDescription],
            AppDbConstants.colTransactionDate: dateStr.isNotEmpty
                ? dateStr
                : parsedDate.toIso8601String(),
            AppDbConstants.colTxDateMs: parsedDate.millisecondsSinceEpoch,
            AppDbConstants.colAccountMask: _nonEmptyOrNull(
              tx[AppDbConstants.colAccountMask],
            ),
            AppDbConstants.colBankName: _nonEmptyOrNull(
              tx[AppDbConstants.colBankName],
            ),
            AppDbConstants.colPaymentMethod:
                tx[AppDbConstants.colPaymentMethod]?.toString() ?? 'UPI',
            AppDbConstants.colReferenceNumber: refNo?.toUpperCase(),
            AppDbConstants.colDetectionSource:
                tx[AppDbConstants.colDetectionSource]?.toString() ??
                AppConstants.sourceManual,
            AppDbConstants.colOriginalSms: _nonEmptyOrNull(
              tx[AppDbConstants.colOriginalSms],
            ),
            AppDbConstants.colSmsSender: _nonEmptyOrNull(
              tx[AppDbConstants.colSmsSender],
            ),
            AppDbConstants.colSmsId: smsId,
            AppDbConstants.colSmsHash: smsHash,
            AppDbConstants.colNotes: _nonEmptyOrNull(
              tx[AppDbConstants.colNotes],
            ),
            AppDbConstants.colCreatedAt:
                tx[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
            AppDbConstants.colUpdatedAt:
                tx[AppDbConstants.colUpdatedAt]?.toString() ?? nowIso,
          });
        }

        final db = await AppDatabase().database;
        int importedCount = 0;
        int skippedCount = 0;

        await db.transaction((txn) async {
          final isReplace = mode == ImportMode.replace;
          final catNameToId = <String, String>{};
          final existingCatLower = <String, ({String id, String name})>{};

          if (isReplace) {
            await txn.delete(AppDbConstants.tableTransactions);
            await txn.delete(AppDbConstants.tableBudgets);
            await txn.delete(AppDbConstants.tableAccounts);
            await txn.delete(AppDbConstants.tableMerchantRules);
            if (hasSmsLogs) {
              await txn.delete(AppDbConstants.tableSmsLogs);
            }
            if (hasProcessedSms) {
              await txn.delete(AppDbConstants.tableProcessedSms);
            }
            if (categories.isNotEmpty) {
              await txn.delete(AppDbConstants.tableCategories);
              for (final cat in categories) {
                final newId = ensureUuid(cat[AppDbConstants.colId]);
                final name =
                    cat[AppDbConstants.colName]?.toString().trim() ?? 'Other';
                catNameToId[name] = newId;
                existingCatLower[name.toLowerCase()] = (id: newId, name: name);
                await txn.insert(AppDbConstants.tableCategories, {
                  ...cat,
                  AppDbConstants.colId: newId,
                  AppDbConstants.colName: name,
                  AppDbConstants.colCreatedAt:
                      cat[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
                }, conflictAlgorithm: ConflictAlgorithm.replace);
              }
            } else {
              final existingCats = await txn.query(
                AppDbConstants.tableCategories,
              );
              for (final cat in existingCats) {
                final name = cat[AppDbConstants.colName]?.toString();
                final id = cat[AppDbConstants.colId]?.toString();
                if (name != null && id != null) {
                  catNameToId[name] = id;
                  existingCatLower[name.toLowerCase()] = (id: id, name: name);
                }
              }
            }
          } else {
            // Merge mode: preserve all existing categories, read history & records
            final existingCats = await txn.query(
              AppDbConstants.tableCategories,
            );
            for (final cat in existingCats) {
              final name = cat[AppDbConstants.colName]?.toString();
              final id = cat[AppDbConstants.colId]?.toString();
              if (name != null && id != null) {
                catNameToId[name] = id;
                existingCatLower[name.toLowerCase()] = (id: id, name: name);
              }
            }
            for (final cat in categories) {
              final name =
                  cat[AppDbConstants.colName]?.toString().trim() ?? 'Other';
              final key = name.toLowerCase();
              if (!existingCatLower.containsKey(key)) {
                final newId = ensureUuid(cat[AppDbConstants.colId]);
                await txn.insert(AppDbConstants.tableCategories, {
                  ...cat,
                  AppDbConstants.colId: newId,
                  AppDbConstants.colName: name,
                  AppDbConstants.colCreatedAt:
                      cat[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
                }, conflictAlgorithm: ConflictAlgorithm.ignore);
                catNameToId[name] = newId;
                existingCatLower[key] = (id: newId, name: name);
              }
            }
          }

          // Snapshot pre-existing rows BEFORE merging so duplicate rows within
          // the same backup file are not collapsed against each other.
          final mergeIndex = isReplace
              ? null
              : await _loadExistingTxIndex(txn);
          final consumedIds = <String>{};

          for (final tx in normalizedTransactions) {
            final catName = tx[AppDbConstants.colCategoryName] as String;
            final existingCatEntry = existingCatLower[catName.toLowerCase()];
            final existingCatId = tx[AppDbConstants.colCategoryId]?.toString();
            final resolvedCatId =
                existingCatEntry?.id ??
                ((existingCatId != null && existingCatId.length > 10)
                    ? existingCatId
                    : catNameToId[catName]);
            final resolvedCatName = existingCatEntry?.name ?? catName;

            if (mergeIndex != null) {
              final matched = _findMatchingExistingTx(
                mergeIndex,
                consumedIds,
                id: tx[AppDbConstants.colId] as String,
                amountPaise: tx[AppDbConstants.colAmount] as int,
                type: tx[AppDbConstants.colType] as String,
                txDateMs: tx[AppDbConstants.colTxDateMs] as int,
                bankName: tx[AppDbConstants.colBankName] as String?,
                accountMask: tx[AppDbConstants.colAccountMask] as String?,
                referenceNumber: tx[AppDbConstants.colReferenceNumber] as String?,
                detectionSource: tx[AppDbConstants.colDetectionSource] as String,
                paymentMethod: tx[AppDbConstants.colPaymentMethod] as String,
                merchant: tx[AppDbConstants.colMerchant] as String,
                notes: tx[AppDbConstants.colNotes] as String?,
                originalSms: tx[AppDbConstants.colOriginalSms] as String?,
                smsId: tx[AppDbConstants.colSmsId] as String?,
                smsHash: tx[AppDbConstants.colSmsHash] as String?,
              );
              if (matched != null) {
                consumedIds.add(matched.id);
                await _backfillExistingTxMetadata(
                  txn,
                  existing: matched,
                  smsId: tx[AppDbConstants.colSmsId] as String?,
                  smsHash: tx[AppDbConstants.colSmsHash] as String?,
                  originalSms: tx[AppDbConstants.colOriginalSms] as String?,
                  smsSender: tx[AppDbConstants.colSmsSender] as String?,
                  referenceNumber:
                      tx[AppDbConstants.colReferenceNumber] as String?,
                );
                await _seedProcessedSmsForTx(txn, tx, txId: matched.id, nowIso: nowIso);
                skippedCount++;
                continue;
              }
            }

            final txToInsert = await _sanitizeUniqueColumns(
              txn,
              {
                ...tx,
                AppDbConstants.colCategoryId: resolvedCatId,
                AppDbConstants.colCategoryName: resolvedCatName,
              },
            );
            final insertedRowId = await txn.insert(
              AppDbConstants.tableTransactions,
              txToInsert,
              conflictAlgorithm: isReplace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
            if (insertedRowId <= 0) {
              skippedCount++;
              continue;
            }
            await _seedProcessedSmsForTx(
              txn,
              txToInsert,
              txId: txToInsert[AppDbConstants.colId] as String,
              nowIso: nowIso,
            );
            importedCount++;
          }

          for (final bud in budgets) {
            final catName =
                bud[AppDbConstants.colCategoryName]?.toString() ?? 'Other';
            final catEntry = existingCatLower[catName.toLowerCase()];
            await txn.insert(
              AppDbConstants.tableBudgets,
              {
                ...bud,
                AppDbConstants.colId: ensureUuid(bud[AppDbConstants.colId]),
                AppDbConstants.colCategoryId:
                    catEntry?.id ??
                    catNameToId[catName] ??
                    bud[AppDbConstants.colCategoryId],
                AppDbConstants.colLimitAmount: toPaiseValue(
                  bud[AppDbConstants.colLimitAmount],
                ),
                AppDbConstants.colCreatedAt:
                    bud[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
              },
              conflictAlgorithm: isReplace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }
          for (final s in senders) {
            await txn.insert(
              AppDbConstants.tableBankSenders,
              {
                ...s,
                AppDbConstants.colId: ensureUuid(s[AppDbConstants.colId]),
                AppDbConstants.colCreatedAt:
                    s[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
              },
              conflictAlgorithm: isReplace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }
          for (final acc in accounts) {
            final mask = acc[AppDbConstants.colAccountMask]?.toString() ?? '';
            final incomingUpdated =
                DateTime.tryParse(
                  acc[AppDbConstants.colBalanceUpdatedAt]?.toString() ?? '',
                );
            if (!isReplace && mask.isNotEmpty) {
              final existing = await txn.query(
                AppDbConstants.tableAccounts,
                columns: [AppDbConstants.colBalanceUpdatedAt],
                where: '${AppDbConstants.colAccountMask} = ?',
                whereArgs: [mask],
                limit: 1,
              );
              if (existing.isNotEmpty) {
                final prevUpdated = DateTime.tryParse(
                  existing.first[AppDbConstants.colBalanceUpdatedAt]
                          ?.toString() ??
                      '',
                );
                if (prevUpdated != null &&
                    (incomingUpdated == null ||
                        incomingUpdated.isBefore(prevUpdated))) {
                  continue;
                }
              }
            }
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
            await txn.insert(
              AppDbConstants.tableMerchantRules,
              {
                ...rule,
                AppDbConstants.colId: ensureUuid(rule[AppDbConstants.colId]),
                AppDbConstants.colUpdatedAt:
                    rule[AppDbConstants.colUpdatedAt]?.toString() ?? nowIso,
              },
              conflictAlgorithm: isReplace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }

          for (final log in smsLogs) {
            final sender = log[AppDbConstants.colSenderId]?.toString() ?? '';
            final body = log[AppDbConstants.colBody]?.toString() ?? '';
            final receivedAt =
                log[AppDbConstants.colReceivedAt]?.toString() ?? '';
            if (sender.isEmpty || body.isEmpty || receivedAt.isEmpty) continue;
            if (!isReplace) {
              final existing = await txn.query(
                AppDbConstants.tableSmsLogs,
                columns: [AppDbConstants.colId],
                where:
                    '${AppDbConstants.colSenderId} = ? AND ${AppDbConstants.colBody} = ? AND ${AppDbConstants.colReceivedAt} = ?',
                whereArgs: [sender, body, receivedAt],
                limit: 1,
              );
              if (existing.isNotEmpty) continue;
            }
            await txn.insert(
              AppDbConstants.tableSmsLogs,
              {
                ...log,
                AppDbConstants.colId: ensureUuid(log[AppDbConstants.colId]),
                AppDbConstants.colParsedAmount:
                    log[AppDbConstants.colParsedAmount] != null
                    ? toPaiseValue(log[AppDbConstants.colParsedAmount])
                    : null,
                AppDbConstants.colCreatedAt:
                    log[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
              },
              conflictAlgorithm: isReplace
                  ? ConflictAlgorithm.replace
                  : ConflictAlgorithm.ignore,
            );
          }

          for (final proc in processedSmsRows) {
            final receivedMs =
                (proc[AppDbConstants.colReceivedAtMs] as num?)?.toInt();
            if (receivedMs == null) continue;
            await txn.insert(
              AppDbConstants.tableProcessedSms,
              {
                AppDbConstants.colId: ensureUuid(proc[AppDbConstants.colId]),
                AppDbConstants.colSmsId: _nonEmptyOrNull(
                  proc[AppDbConstants.colSmsId],
                ),
                AppDbConstants.colSmsHash: _nonEmptyOrNull(
                  proc[AppDbConstants.colSmsHash],
                ),
                AppDbConstants.colBodyFingerprint: _nonEmptyOrNull(
                  proc[AppDbConstants.colBodyFingerprint],
                ),
                AppDbConstants.colReceivedAtMs: receivedMs,
                AppDbConstants.colStatus:
                    proc[AppDbConstants.colStatus]?.toString() ??
                    AppConstants.smsStatusParsed,
                AppDbConstants.colTransactionId: _nonEmptyOrNull(
                  proc[AppDbConstants.colTransactionId],
                ),
                AppDbConstants.colCreatedAt:
                    proc[AppDbConstants.colCreatedAt]?.toString() ?? nowIso,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        });

        DateTime? latestTxDate;
        for (final tx in normalizedTransactions) {
          final rawMs = tx[AppDbConstants.colTxDateMs];
          final parsedDate = (rawMs is num)
              ? DateTime.fromMillisecondsSinceEpoch(rawMs.toInt())
              : DateTime.tryParse(
                  tx[AppDbConstants.colTransactionDate]?.toString() ?? '',
                );
          if (parsedDate != null &&
              (latestTxDate == null || parsedDate.isAfter(latestTxDate))) {
            latestTxDate = parsedDate;
          }
        }
        await _setLastScanBaseline(
          latestTxDate,
          forceReset: mode == ImportMode.replace,
        );
        if (mode == ImportMode.replace) {
          await AppSp.clearImportedCsvRange();
        }

        return BackupImportResult(
          importedCount: importedCount,
          skippedCount: skippedCount,
          mode: mode,
        );
      } on LocalException {
        rethrow;
      } catch (e) {
        throw LocalException('Backup file is corrupted or unreadable', cause: e);
      }
    });
  }

  /// Restores transactions from the 10-column Budgetify/SpendTrack CSV format
  /// (and optional trailing metadata columns `Reference,Payment Method,Source,SmsId,SmsHash,TimestampMs`).
  /// Also supports the legacy 9-column SpendTrack export format.
  Future<int> restoreBackupFromCsv(
    String csvContent, {
    ImportMode mode = ImportMode.merge,
  }) async {
    final result = await restoreBackupFromCsvWithResult(
      csvContent,
      mode: mode,
    );
    return result.importedCount;
  }

  Future<BackupImportResult> restoreBackupFromCsvWithResult(
    String csvContent, {
    ImportMode mode = ImportMode.merge,
  }) {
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
        int colIndex(List<String> names) {
          for (final name in names) {
            final idx = header.indexOf(name);
            if (idx != -1) return idx;
          }
          return -1;
        }

        final idxDate = colIndex(const ['date']);
        final idxTime = colIndex(const ['time']);
        final idxType = colIndex(const ['type']);
        final idxAmount = colIndex(const ['amount']);
        final idxCategory = colIndex(const ['category']);
        final idxMerchant = colIndex(const ['merchant']);
        final idxAccount = colIndex(const ['account']);
        final idxBank = colIndex(const ['bank']);
        final idxNotes = colIndex(const ['notes']);
        final idxMethod = colIndex(const ['payment method', 'payment_method']);
        final idxSource = colIndex(const ['source', 'detection_source']);
        final idxRef = colIndex(const ['reference', 'reference_number']);
        final idxSmsId = colIndex(const ['smsid', 'sms_id']);
        final idxSmsHash = colIndex(const ['smshash', 'sms_hash']);
        final idxTimestampMs = colIndex(const ['timestampms', 'timestamp_ms']);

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
          final rawTsMs = int.tryParse(cell(row, idxTimestampMs));
          final txDate = (rawTsMs != null && rawTsMs > 0)
              ? DateTime.fromMillisecondsSinceEpoch(rawTsMs)
              : _parseCsvDateTime(rawDate, rawTime);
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
          final rawSmsId = cell(row, idxSmsId);
          final rawSmsHash = cell(row, idxSmsHash);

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
              referenceNumber: rawRef.isEmpty ? null : rawRef.toUpperCase(),
              detectionSource: detectionSource,
              notes: notes,
              smsId: rawSmsId.isEmpty ? null : rawSmsId,
              smsHash: rawSmsHash.isEmpty ? null : rawSmsHash,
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
        int skippedCount = 0;

        await db.transaction((txn) async {
          final isReplace = mode == ImportMode.replace;
          if (isReplace) {
            await txn.delete(AppDbConstants.tableTransactions);
            await txn.delete(AppDbConstants.tableBudgets);
            await txn.delete(AppDbConstants.tableAccounts);
            await txn.delete(AppDbConstants.tableMerchantRules);
            // Intentionally preserve processed_sms & sms_logs so previously
            // read SMS messages stay marked as read after replacing transactions.
          }

          await SeedData.seedDefaultCategoriesAndSenders(txn);

          final existingCats = await txn.query(AppDbConstants.tableCategories);
          final catByLowerName = <String, ({String id, String name})>{};
          int maxSortOrder = 0;
          for (final row in existingCats) {
            final id = row[AppDbConstants.colId]?.toString();
            final name = row[AppDbConstants.colName]?.toString();
            final sortOrder =
                (row[AppDbConstants.colSortOrder] as num?)?.toInt() ?? 0;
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

          final mergeIndex = isReplace
              ? null
              : await _loadExistingTxIndex(txn);
          final consumedIds = <String>{};

          for (final item in parsedRows) {
            final catEntry = catByLowerName[item.categoryName.toLowerCase()];
            final resolvedCatName = catEntry?.name ?? item.categoryName;
            final resolvedCatId = catEntry?.id;
            final txDateMs = item.transactionDate.millisecondsSinceEpoch;

            if (mergeIndex != null) {
              final matched = _findMatchingExistingTx(
                mergeIndex,
                consumedIds,
                id: null,
                amountPaise: item.amountPaise,
                type: item.type,
                txDateMs: txDateMs,
                bankName: item.bankName,
                accountMask: item.accountMask,
                referenceNumber: item.referenceNumber,
                detectionSource: item.detectionSource,
                paymentMethod: item.paymentMethod,
                merchant: item.merchant,
                notes: item.notes,
                originalSms: null,
                smsId: item.smsId,
                smsHash: item.smsHash,
              );
              if (matched != null) {
                consumedIds.add(matched.id);
                await _backfillExistingTxMetadata(
                  txn,
                  existing: matched,
                  smsId: item.smsId,
                  smsHash: item.smsHash,
                  originalSms: null,
                  smsSender: null,
                  referenceNumber: item.referenceNumber,
                );
                await _seedProcessedSmsForTx(
                  txn,
                  {
                    AppDbConstants.colSmsId: item.smsId,
                    AppDbConstants.colSmsHash: item.smsHash,
                    AppDbConstants.colTxDateMs: txDateMs,
                  },
                  txId: matched.id,
                  nowIso: nowIso,
                );
                skippedCount++;
                continue;
              }
            }

            final newId = _uuid.v4();
            final txToInsert = await _sanitizeUniqueColumns(txn, {
              AppDbConstants.colId: newId,
              AppDbConstants.colAmount: item.amountPaise,
              AppDbConstants.colType: item.type,
              AppDbConstants.colCategoryId: resolvedCatId,
              AppDbConstants.colCategoryName: resolvedCatName,
              AppDbConstants.colMerchant: item.merchant,
              AppDbConstants.colDescription: null,
              AppDbConstants.colTransactionDate:
                  item.transactionDate.toIso8601String(),
              AppDbConstants.colTxDateMs: txDateMs,
              AppDbConstants.colAccountMask: item.accountMask,
              AppDbConstants.colBankName: item.bankName,
              AppDbConstants.colPaymentMethod: item.paymentMethod,
              AppDbConstants.colReferenceNumber: item.referenceNumber,
              AppDbConstants.colDetectionSource: item.detectionSource,
              AppDbConstants.colOriginalSms: null,
              AppDbConstants.colSmsSender: null,
              AppDbConstants.colSmsId: item.smsId,
              AppDbConstants.colSmsHash: item.smsHash,
              AppDbConstants.colNotes: item.notes,
              AppDbConstants.colCreatedAt: nowIso,
              AppDbConstants.colUpdatedAt: nowIso,
            });
            final insertedRowId = await txn.insert(
              AppDbConstants.tableTransactions,
              txToInsert,
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            if (insertedRowId <= 0) {
              skippedCount++;
              continue;
            }
            await _seedProcessedSmsForTx(
              txn,
              txToInsert,
              txId: newId,
              nowIso: nowIso,
            );
            importedCount++;
          }
        });

        DateTime? earliestTxDate;
        DateTime? latestTxDate;
        bool hasSmsIdentity = false;
        for (final item in parsedRows) {
          if (item.smsId != null || item.smsHash != null) {
            hasSmsIdentity = true;
          }
          if (earliestTxDate == null ||
              item.transactionDate.isBefore(earliestTxDate)) {
            earliestTxDate = item.transactionDate;
          }
          if (latestTxDate == null ||
              item.transactionDate.isAfter(latestTxDate)) {
            latestTxDate = item.transactionDate;
          }
        }
        await _setLastScanBaseline(
          latestTxDate,
          forceReset: mode == ImportMode.replace,
        );
        if (mode == ImportMode.replace) {
          if (!hasSmsIdentity &&
              earliestTxDate != null &&
              latestTxDate != null) {
            final minDayStart = DateTime(
              earliestTxDate.year,
              earliestTxDate.month,
              earliestTxDate.day,
            ).millisecondsSinceEpoch;
            await AppSp.setImportedCsvRange(
              minMs: minDayStart,
              maxMs: latestTxDate.millisecondsSinceEpoch,
            );
          } else {
            await AppSp.clearImportedCsvRange();
          }
        }

        return BackupImportResult(
          importedCount: importedCount,
          skippedCount: skippedCount,
          mode: mode,
        );
      } on LocalException {
        rethrow;
      } catch (e) {
        throw LocalException('CSV file could not be imported', cause: e);
      }
    });
  }

  String? _nonEmptyOrNull(Object? raw) {
    final s = raw?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  Future<Map<String, Object?>> _sanitizeUniqueColumns(
    DatabaseExecutor txn,
    Map<String, Object?> tx,
  ) async {
    final copy = Map<String, Object?>.from(tx);
    final smsId = _nonEmptyOrNull(copy[AppDbConstants.colSmsId]);
    if (smsId != null) {
      final existing = await txn.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where: '${AppDbConstants.colSmsId} = ?',
        whereArgs: [smsId],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        copy[AppDbConstants.colSmsId] = null;
      }
    }
    final smsHash = _nonEmptyOrNull(copy[AppDbConstants.colSmsHash]);
    if (smsHash != null) {
      final existing = await txn.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where: '${AppDbConstants.colSmsHash} = ?',
        whereArgs: [smsHash],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        copy[AppDbConstants.colSmsHash] = null;
      }
    }
    return copy;
  }

  Future<void> _seedProcessedSmsForTx(
    DatabaseExecutor txn,
    Map<String, Object?> tx, {
    required String txId,
    required String nowIso,
  }) async {
    final smsId = _nonEmptyOrNull(tx[AppDbConstants.colSmsId]);
    final smsHash = _nonEmptyOrNull(tx[AppDbConstants.colSmsHash]);
    if (smsId == null && smsHash == null) return;
    final dateMs = (tx[AppDbConstants.colTxDateMs] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    final sender = _nonEmptyOrNull(tx[AppDbConstants.colSmsSender]);
    final orig = _nonEmptyOrNull(tx[AppDbConstants.colOriginalSms]);
    final fp = (sender != null && orig != null)
        ? SmsParserEngine.computeBodyFingerprint(sender, orig)
        : null;

    final existingById = smsId != null
        ? await txn.query(
            AppDbConstants.tableProcessedSms,
            columns: [AppDbConstants.colId, AppDbConstants.colSmsHash],
            where: '${AppDbConstants.colSmsId} = ?',
            whereArgs: [smsId],
            limit: 1,
          )
        : const <Map<String, Object?>>[];
    final existingByHash = smsHash != null
        ? await txn.query(
            AppDbConstants.tableProcessedSms,
            columns: [AppDbConstants.colId, AppDbConstants.colSmsId],
            where: '${AppDbConstants.colSmsHash} = ?',
            whereArgs: [smsHash],
            limit: 1,
          )
        : const <Map<String, Object?>>[];

    if (existingByHash.isNotEmpty &&
        smsId != null &&
        existingById.isEmpty) {
      final hashRow = existingByHash.first;
      final rowSmsId = hashRow[AppDbConstants.colSmsId]?.toString();
      if (rowSmsId == null || rowSmsId.isEmpty) {
        await txn.update(
          AppDbConstants.tableProcessedSms,
          {AppDbConstants.colSmsId: smsId},
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [hashRow[AppDbConstants.colId]],
        );
        return;
      }
    }
    if (existingById.isNotEmpty &&
        smsHash != null &&
        existingByHash.isEmpty) {
      final idRow = existingById.first;
      final rowHash = idRow[AppDbConstants.colSmsHash]?.toString();
      if (rowHash == null || rowHash.isEmpty) {
        await txn.update(
          AppDbConstants.tableProcessedSms,
          {AppDbConstants.colSmsHash: smsHash},
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [idRow[AppDbConstants.colId]],
        );
        return;
      }
    }

    final safeSmsId = existingById.isEmpty ? smsId : null;
    final safeHash = existingByHash.isEmpty ? smsHash : null;
    if (safeSmsId == null && safeHash == null) return;

    await txn.insert(
      AppDbConstants.tableProcessedSms,
      {
        AppDbConstants.colId: _uuid.v4(),
        AppDbConstants.colSmsId: safeSmsId,
        AppDbConstants.colSmsHash: safeHash,
        AppDbConstants.colBodyFingerprint: fp,
        AppDbConstants.colReceivedAtMs: dateMs,
        AppDbConstants.colStatus: AppConstants.smsStatusParsed,
        AppDbConstants.colTransactionId: txId,
        AppDbConstants.colCreatedAt: nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> _backfillExistingTxMetadata(
    DatabaseExecutor txn, {
    required _ExistingTxSnap existing,
    required String? smsId,
    required String? smsHash,
    required String? originalSms,
    required String? smsSender,
    required String? referenceNumber,
  }) async {
    final updates = <String, Object?>{};
    final incomingHasRealId =
        smsId != null && !SmsParserEngine.isSyntheticSmsId(smsId);

    if (smsId != null &&
        (existing.smsId == null ||
            (SmsParserEngine.isSyntheticSmsId(existing.smsId) &&
                incomingHasRealId))) {
      final conflict = await txn.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where:
            '${AppDbConstants.colSmsId} = ? AND ${AppDbConstants.colId} != ?',
        whereArgs: [smsId, existing.id],
        limit: 1,
      );
      if (conflict.isEmpty) updates[AppDbConstants.colSmsId] = smsId;
    }
    if (smsHash != null && existing.smsHash == null) {
      final conflict = await txn.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where:
            '${AppDbConstants.colSmsHash} = ? AND ${AppDbConstants.colId} != ?',
        whereArgs: [smsHash, existing.id],
        limit: 1,
      );
      if (conflict.isEmpty) updates[AppDbConstants.colSmsHash] = smsHash;
    }
    if (originalSms != null && existing.originalSms == null) {
      updates[AppDbConstants.colOriginalSms] = originalSms;
    }
    if (smsSender != null && existing.smsSender == null) {
      updates[AppDbConstants.colSmsSender] = smsSender;
    }
    if (referenceNumber != null && existing.referenceNumber == null) {
      updates[AppDbConstants.colReferenceNumber] = referenceNumber;
    }
    if (updates.isNotEmpty) {
      await txn.update(
        AppDbConstants.tableTransactions,
        updates,
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [existing.id],
      );
    }
  }

  Future<_ExistingTxIndex> _loadExistingTxIndex(DatabaseExecutor txn) async {
    final rows = await txn.query(
      AppDbConstants.tableTransactions,
      columns: [
        AppDbConstants.colId,
        AppDbConstants.colAmount,
        AppDbConstants.colType,
        AppDbConstants.colTransactionDate,
        AppDbConstants.colTxDateMs,
        AppDbConstants.colBankName,
        AppDbConstants.colAccountMask,
        AppDbConstants.colReferenceNumber,
        AppDbConstants.colDetectionSource,
        AppDbConstants.colPaymentMethod,
        AppDbConstants.colMerchant,
        AppDbConstants.colNotes,
        AppDbConstants.colOriginalSms,
        AppDbConstants.colSmsSender,
        AppDbConstants.colSmsId,
        AppDbConstants.colSmsHash,
      ],
    );

    final byId = <String, _ExistingTxSnap>{};
    final bySmsId = <String, _ExistingTxSnap>{};
    final bySmsHash = <String, _ExistingTxSnap>{};
    final byRef = <String, List<_ExistingTxSnap>>{};
    final byAmount = <int, List<_ExistingTxSnap>>{};

    for (final row in rows) {
      final id = row[AppDbConstants.colId]?.toString() ?? '';
      if (id.isEmpty) continue;
      final amountPaise = MoneyMath.paiseFromDb(row[AppDbConstants.colAmount]);
      final rawMs = row[AppDbConstants.colTxDateMs];
      final txDateMs = (rawMs is num)
          ? rawMs.toInt()
          : (DateTime.tryParse(
                  row[AppDbConstants.colTransactionDate]?.toString() ?? '',
                )?.millisecondsSinceEpoch ??
                0);
      final ref = _nonEmptyOrNull(
        row[AppDbConstants.colReferenceNumber],
      )?.toUpperCase();
      final smsId = _nonEmptyOrNull(row[AppDbConstants.colSmsId]);
      final smsHash = _nonEmptyOrNull(row[AppDbConstants.colSmsHash]);

      final snap = _ExistingTxSnap(
        id: id,
        amountPaise: amountPaise,
        type: row[AppDbConstants.colType]?.toString() ?? AppConstants.typeExpense,
        txDateMs: txDateMs,
        bankName: _nonEmptyOrNull(row[AppDbConstants.colBankName]),
        accountMask: _nonEmptyOrNull(row[AppDbConstants.colAccountMask]),
        referenceNumber: ref,
        detectionSource:
            row[AppDbConstants.colDetectionSource]?.toString() ??
            AppConstants.sourceManual,
        paymentMethod: row[AppDbConstants.colPaymentMethod]?.toString() ?? 'UPI',
        merchant: row[AppDbConstants.colMerchant]?.toString() ?? '',
        notes: _nonEmptyOrNull(row[AppDbConstants.colNotes]),
        originalSms: _nonEmptyOrNull(row[AppDbConstants.colOriginalSms]),
        smsSender: _nonEmptyOrNull(row[AppDbConstants.colSmsSender]),
        smsId: smsId,
        smsHash: smsHash,
      );

      byId[id] = snap;
      if (smsId != null) bySmsId[smsId] = snap;
      if (smsHash != null) bySmsHash[smsHash] = snap;
      if (ref != null) {
        byRef.putIfAbsent('$ref|$amountPaise', () => []).add(snap);
      }
      byAmount.putIfAbsent(amountPaise, () => []).add(snap);
    }

    return _ExistingTxIndex(
      byId: byId,
      bySmsId: bySmsId,
      bySmsHash: bySmsHash,
      byRef: byRef,
      byAmount: byAmount,
    );
  }

  _ExistingTxSnap? _findMatchingExistingTx(
    _ExistingTxIndex index,
    Set<String> consumedIds, {
    required String? id,
    required int amountPaise,
    required String type,
    required int txDateMs,
    required String? bankName,
    required String? accountMask,
    required String? referenceNumber,
    required String detectionSource,
    required String paymentMethod,
    required String merchant,
    required String? notes,
    required String? originalSms,
    required String? smsId,
    required String? smsHash,
  }) {
    bool isAvailable(_ExistingTxSnap s) => !consumedIds.contains(s.id);

    if (id != null) {
      final hit = index.byId[id];
      if (hit != null && isAvailable(hit)) return hit;
    }
    if (smsId != null) {
      final hit = index.bySmsId[smsId];
      if (hit != null && isAvailable(hit)) return hit;
    }
    if (smsHash != null) {
      final hit = index.bySmsHash[smsHash];
      if (hit != null && isAvailable(hit)) return hit;
    }

    final compatibleTypes = SmsParserEngine.compatibleDedupeTypes(type);
    final refUpper = referenceNumber?.trim().toUpperCase();
    if (refUpper != null && refUpper.isNotEmpty) {
      final refHits = index.byRef['$refUpper|$amountPaise'];
      if (refHits != null) {
        for (final hit in refHits) {
          if (isAvailable(hit) && compatibleTypes.contains(hit.type)) {
            return hit;
          }
        }
      }
    }

    final amountCandidates = index.byAmount[amountPaise];
    if (amountCandidates == null || amountCandidates.isEmpty) return null;

    const importedWindowMs = 15 * 60 * 1000;
    const manualNoBankWindowMs = 2 * 60 * 1000;
    final incomingDt = DateTime.fromMillisecondsSinceEpoch(txDateMs);
    final incomingIsMidnight =
        incomingDt.hour == 0 &&
        incomingDt.minute == 0 &&
        incomingDt.second == 0 &&
        incomingDt.millisecond == 0;
    final incomingNormOrig = originalSms != null
        ? SmsParserEngine.normalizeBody(originalSms).toLowerCase()
        : '';

    _ExistingTxSnap? best;
    int bestDiffMs = 1 << 30;

    for (final existing in amountCandidates) {
      if (!isAvailable(existing)) continue;
      if (!compatibleTypes.contains(existing.type)) continue;

      if (smsId != null &&
          existing.smsId != null &&
          !SmsParserEngine.isSyntheticSmsId(smsId) &&
          !SmsParserEngine.isSyntheticSmsId(existing.smsId) &&
          smsId != existing.smsId) {
        continue;
      }
      if (refUpper != null &&
          refUpper.isNotEmpty &&
          existing.referenceNumber != null &&
          refUpper != existing.referenceNumber) {
        continue;
      }
      if (incomingNormOrig.isNotEmpty && existing.originalSms != null) {
        final existingNormOrig =
            SmsParserEngine.normalizeBody(existing.originalSms!).toLowerCase();
        if (existingNormOrig != incomingNormOrig) continue;
      }

      if (!SmsParserEngine.banksAreCompatible(existing.bankName, bankName)) {
        continue;
      }
      if (!SmsParserEngine.accountsAreCompatible(
        existing.accountMask,
        accountMask,
      )) {
        continue;
      }

      final existingDt = DateTime.fromMillisecondsSinceEpoch(existing.txDateMs);
      final existingIsMidnight =
          existingDt.hour == 0 &&
          existingDt.minute == 0 &&
          existingDt.second == 0 &&
          existingDt.millisecond == 0;
      final diffMs = (existing.txDateMs - txDateMs).abs();

      final bothManualNoMeta =
          existing.detectionSource == AppConstants.sourceManual &&
          detectionSource == AppConstants.sourceManual &&
          existing.bankName == null &&
          bankName == null &&
          existing.accountMask == null &&
          accountMask == null &&
          existing.referenceNumber == null &&
          refUpper == null &&
          existing.smsId == null &&
          smsId == null &&
          existing.smsHash == null &&
          smsHash == null;

      final existingIsCash =
          existing.paymentMethod.toLowerCase() == 'cash';
      final incomingIsCash = paymentMethod.toLowerCase() == 'cash';
      if (existingIsCash != incomingIsCash &&
          ((existing.detectionSource == AppConstants.sourceManual &&
                  existing.bankName == null &&
                  existing.accountMask == null) ||
              (detectionSource == AppConstants.sourceManual &&
                  bankName == null &&
                  accountMask == null))) {
        // Never merge a manual Cash transaction with a non-Cash bank/SMS entry.
        continue;
      }

      if (bothManualNoMeta) {
        if (existing.merchant.trim().toLowerCase() !=
            merchant.trim().toLowerCase()) {
          continue;
        }
        if ((existing.notes ?? '').trim().toLowerCase() !=
            (notes ?? '').trim().toLowerCase()) {
          continue;
        }
        if (diffMs > importedWindowMs) continue;
      } else if (existingIsMidnight || incomingIsMidnight) {
        final sameDay =
            existingDt.year == incomingDt.year &&
            existingDt.month == incomingDt.month &&
            existingDt.day == incomingDt.day;
        if (!sameDay) continue;
      } else if ((existing.detectionSource == AppConstants.sourceManual &&
              existing.bankName == null &&
              existing.accountMask == null) ||
          (detectionSource == AppConstants.sourceManual &&
              bankName == null &&
              accountMask == null)) {
        if (diffMs > manualNoBankWindowMs) continue;
      } else {
        if (diffMs > importedWindowMs) continue;
      }

      if (best == null || diffMs < bestDiffMs) {
        best = existing;
        bestDiffMs = diffMs;
      }
    }

    return best;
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

  Future<int> pickAndRestoreBackup({ImportMode mode = ImportMode.merge}) async {
    final result = await pickAndRestoreBackupWithResult(mode: mode);
    return result?.importedCount ?? 0;
  }

  Future<BackupImportResult?> pickAndRestoreBackupWithResult({
    ImportMode mode = ImportMode.merge,
  }) {
    return _runGuardedRestore(() async {
      try {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.any,
        );
        if (result == null || result.files.isEmpty) {
          return null; // User canceled
        }
        final picked = result.files.single;
        if (picked.path != null) {
          return await restoreBackupFromFileWithResult(
            picked.path!,
            mode: mode,
          );
        }
        if (picked.bytes != null) {
          return await restoreBackupFromContentWithResult(
            utf8.decode(picked.bytes!),
            filePath: picked.name,
            mode: mode,
          );
        }
        return null;
      } on LocalException {
        rethrow;
      } catch (e) {
        throw LocalException('Failed to pick or restore backup file', cause: e);
      }
    });
  }
}

class _ExistingTxSnap {
  final String id;
  final int amountPaise;
  final String type;
  final int txDateMs;
  final String? bankName;
  final String? accountMask;
  final String? referenceNumber;
  final String detectionSource;
  final String paymentMethod;
  final String merchant;
  final String? notes;
  final String? originalSms;
  final String? smsSender;
  final String? smsId;
  final String? smsHash;

  const _ExistingTxSnap({
    required this.id,
    required this.amountPaise,
    required this.type,
    required this.txDateMs,
    this.bankName,
    this.accountMask,
    this.referenceNumber,
    required this.detectionSource,
    required this.paymentMethod,
    required this.merchant,
    this.notes,
    this.originalSms,
    this.smsSender,
    this.smsId,
    this.smsHash,
  });
}

class _ExistingTxIndex {
  final Map<String, _ExistingTxSnap> byId;
  final Map<String, _ExistingTxSnap> bySmsId;
  final Map<String, _ExistingTxSnap> bySmsHash;
  final Map<String, List<_ExistingTxSnap>> byRef;
  final Map<int, List<_ExistingTxSnap>> byAmount;

  const _ExistingTxIndex({
    required this.byId,
    required this.bySmsId,
    required this.bySmsHash,
    required this.byRef,
    required this.byAmount,
  });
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
  final String? smsId;
  final String? smsHash;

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
    this.smsId,
    this.smsHash,
  });
}
