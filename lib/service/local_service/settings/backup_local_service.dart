import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';

import '../../../data/models/settings/settings_state_model.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/app_sp.dart';
import '../app_database.dart';
import '../local_exception.dart';

class BackupLocalService {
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
        if (entity is File && entity.path.endsWith('.json')) {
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

  Future<String> exportTransactionsCsv() async {
    try {
      final db = await AppDatabase().database;
      final rows = await db.query(
        AppDbConstants.tableTransactions,
        orderBy: '${AppDbConstants.colTransactionDate} DESC',
      );
      final buffer = StringBuffer();
      buffer.writeln(
        'Date,Merchant,Category,Type,Amount,Payment Method,Account,Source,Reference',
      );
      for (final row in rows) {
        final date = _csvEscape(
          '${row[AppDbConstants.colTransactionDate] ?? ''}',
        );
        final merchant = _csvEscape('${row[AppDbConstants.colMerchant] ?? ''}');
        final cat = _csvEscape('${row[AppDbConstants.colCategoryName] ?? ''}');
        final type = _csvEscape('${row[AppDbConstants.colType] ?? ''}');
        final amount = '${row[AppDbConstants.colAmount] ?? 0}';
        final method = _csvEscape(
          '${row[AppDbConstants.colPaymentMethod] ?? ''}',
        );
        final account = _csvEscape(
          '${row[AppDbConstants.colAccountMask] ?? ''}',
        );
        final source = _csvEscape(
          '${row[AppDbConstants.colDetectionSource] ?? ''}',
        );
        final ref = _csvEscape(
          '${row[AppDbConstants.colReferenceNumber] ?? ''}',
        );
        buffer.writeln(
          '$date,$merchant,$cat,$type,$amount,$method,$account,$source,$ref',
        );
      }

      final dir = await _backupDir();
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final file = File(p.join(dir.path, 'spendtrack_transactions_$stamp.csv'));
      await file.writeAsString(buffer.toString());
      return file.path;
    } catch (e) {
      throw LocalException('Unable to export transactions CSV', cause: e);
    }
  }

  Future<int> restoreBackupFromFile(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw const LocalException('Backup file could not be found');
      }
      final raw = await file.readAsString();
      return await restoreBackupFromJson(raw);
    } on LocalException {
      rethrow;
    } catch (e) {
      throw LocalException('Backup restoration failed', cause: e);
    }
  }

  Future<int> restoreBackupFromJson(String jsonContent) async {
    try {
      final decoded = jsonDecode(jsonContent);
      final appName = decoded is Map ? decoded['app'] : null;
      if (decoded is! Map ||
          (appName != 'SpendTrack' && appName != 'PaisaFlow') ||
          decoded['transactions'] is! List) {
        throw const LocalException('Invalid SpendTrack backup file format');
      }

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

      // Validate transaction rows before touching existing user database
      for (final tx in transactions) {
        final amt = tx[AppDbConstants.colAmount];
        final merchant =
            tx[AppDbConstants.colMerchant]?.toString().trim() ?? '';
        final dateStr = tx[AppDbConstants.colTransactionDate]?.toString() ?? '';
        if (amt is! num ||
            amt <= 0 ||
            merchant.isEmpty ||
            DateTime.tryParse(dateStr) == null) {
          throw const LocalException(
            'Backup contains invalid or corrupted transaction records',
          );
        }
      }

      final db = await AppDatabase().database;
      int restoredCount = 0;

      await db.transaction((txn) async {
        await txn.delete(AppDbConstants.tableTransactions);
        await txn.delete(AppDbConstants.tableBudgets);
        await txn.delete(AppDbConstants.tableSmsLogs);
        await txn.delete(AppDbConstants.tableAccounts);
        await txn.delete(AppDbConstants.tableMerchantRules);
        if (categories.isNotEmpty) {
          await txn.delete(AppDbConstants.tableCategories);
          for (final cat in categories) {
            await txn.insert(
              AppDbConstants.tableCategories,
              cat,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
        for (final tx in transactions) {
          await txn.insert(
            AppDbConstants.tableTransactions,
            tx,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          restoredCount++;
        }
        for (final bud in budgets) {
          await txn.insert(
            AppDbConstants.tableBudgets,
            bud,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        for (final s in senders) {
          await txn.insert(
            AppDbConstants.tableBankSenders,
            s,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        for (final acc in accounts) {
          await txn.insert(
            AppDbConstants.tableAccounts,
            acc,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        for (final rule in merchantRules) {
          await txn.insert(
            AppDbConstants.tableMerchantRules,
            rule,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });

      return restoredCount;
    } on LocalException {
      rethrow;
    } catch (e) {
      throw LocalException('Backup file is corrupted or unreadable', cause: e);
    }
  }

  String _csvEscape(String value) {
    // Prevent CSV formula injection when opened in spreadsheet software
    var safe = value;
    if (safe.isNotEmpty &&
        const ['=', '+', '-', '@', '\t', '\r'].contains(safe[0])) {
      safe = "'$safe";
    }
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

  Future<int> pickAndRestoreBackup() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (result == null || result.files.single.path == null) {
        return 0; // User canceled
      }
      return await restoreBackupFromFile(result.files.single.path!);
    } on LocalException {
      rethrow;
    } catch (e) {
      throw LocalException('Failed to pick or restore backup file', cause: e);
    }
  }
}
