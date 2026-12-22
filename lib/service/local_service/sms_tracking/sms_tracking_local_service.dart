import 'dart:async';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/sms_tracking/bank_sender_model.dart';
import '../../../data/models/sms_tracking/sms_log_model.dart';
import '../../../data/models/transaction/transaction_model.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/app_sp.dart';
import '../../../util/common_methods.dart';
import '../../../util/money_math.dart';
import '../app_database.dart';
import '../local_exception.dart';
import '../sms/android_sms_channel.dart';
import '../sms/sms_parser_engine.dart';

class SmsTrackingLocalService {
  final AndroidSmsChannel _smsChannel;
  static Future<void>? _pendingLock;

  SmsTrackingLocalService({AndroidSmsChannel? smsChannel})
    : _smsChannel = smsChannel ?? AndroidSmsChannel();

  Future<T> _withSyncLock<T>(Future<T> Function() action) async {
    while (_pendingLock != null) {
      await _pendingLock;
    }
    final completer = Completer<void>();
    _pendingLock = completer.future;
    try {
      return await action();
    } finally {
      _pendingLock = null;
      completer.complete();
    }
  }

  Future<SmsTrackingOverview> fetchOverview() async {
    try {
      final db = await AppDatabase().database;
      final permStatus = await _smsChannel.checkPermission();
      final bool hasPermission;
      if (permStatus == SmsPermissionStatus.unavailable) {
        hasPermission = AppSp.isSmsPermissionGranted;
      } else {
        hasPermission = permStatus == SmsPermissionStatus.granted;
        await AppSp.setSmsPermissionGranted(hasPermission);
      }

      final logStatsRows = await db.rawQuery('''
        SELECT ${AppDbConstants.colStatus} AS status, COUNT(*) AS cnt
        FROM ${AppDbConstants.tableSmsLogs}
        GROUP BY ${AppDbConstants.colStatus}
      ''');

      int parsed = 0;
      int ignored = 0;
      int unrecognized = 0;
      int duplicate = 0;

      for (final row in logStatsRows) {
        final s = row['status'] as String? ?? '';
        final cnt = (row['cnt'] as num?)?.toInt() ?? 0;
        switch (s) {
          case AppConstants.smsStatusParsed:
            parsed = cnt;
            break;
          case AppConstants.smsStatusIgnored:
            ignored = cnt;
            break;
          case AppConstants.smsStatusUnrecognized:
            unrecognized = cnt;
            break;
          case AppConstants.smsStatusDuplicate:
            duplicate = cnt;
            break;
        }
      }

      // Also include SMS transactions count if higher than log parsed count
      final smsTxRows = await db.rawQuery(
        '''
        SELECT COUNT(*) AS cnt
        FROM ${AppDbConstants.tableTransactions}
        WHERE ${AppDbConstants.colDetectionSource} = ?
      ''',
        [AppConstants.sourceSms],
      );
      final smsTxCount = (smsTxRows.first['cnt'] as num?)?.toInt() ?? 0;
      final validTx = smsTxCount > parsed ? smsTxCount : parsed;
      final totalAnalyzed = validTx + ignored + unrecognized + duplicate;

      final senderRows = await db.query(
        AppDbConstants.tableBankSenders,
        orderBy: '${AppDbConstants.colBankName} ASC',
      );
      final senders = senderRows.map(BankSenderModel.fromMap).toList();

      final unrecRows = await db.query(
        AppDbConstants.tableSmsLogs,
        where: '${AppDbConstants.colStatus} = ?',
        whereArgs: [AppConstants.smsStatusUnrecognized],
        orderBy: '${AppDbConstants.colReceivedAt} DESC',
        limit: 25,
      );
      final unrecLogs = unrecRows.map(SmsLogModel.fromMap).toList();

      return SmsTrackingOverview(
        autoTrackingEnabled: AppSp.isAutoTrackingEnabled,
        hasSmsPermission: hasPermission,
        lastScanAt: AppSp.lastScanTime,
        totalAnalyzed: totalAnalyzed,
        validTransactions: validTx,
        ignoredMessages: ignored,
        unrecognizedMessages: unrecognized,
        duplicateMessages: duplicate,
        detectTransfers: AppSp.detectTransfers,
        detectRefunds: AppSp.detectRefunds,
        senders: senders,
        unrecognizedLogs: unrecLogs,
      );
    } catch (e) {
      throw LocalException('Unable to load SMS tracking status', cause: e);
    }
  }

  Future<SmsPermissionStatus> requestSmsPermission() async {
    final status = await _smsChannel.requestPermission();
    await AppSp.setSmsPermissionGranted(status == SmsPermissionStatus.granted);
    return status;
  }

  Future<bool> openSystemSettings() => _smsChannel.openAppSettings();

  Future<void> toggleBankSender(String id, bool enabled) async {
    try {
      final db = await AppDatabase().database;
      await db.update(
        AppDbConstants.tableBankSenders,
        {AppDbConstants.colIsEnabled: enabled ? 1 : 0},
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [id],
      );
    } catch (e) {
      throw LocalException('Unable to update bank sender preference', cause: e);
    }
  }

  Future<void> addBankSender({
    required String senderCode,
    required String bankName,
  }) async {
    try {
      final db = await AppDatabase().database;
      final model = BankSenderModel(
        senderCode: senderCode.trim().toUpperCase(),
        bankName: bankName.trim(),
        createdAt: DateTime.now(),
      );
      await db.insert(
        AppDbConstants.tableBankSenders,
        model.toMap(),
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
    } catch (e) {
      throw LocalException('Sender ID already exists or invalid', cause: e);
    }
  }

  Future<Map<String, String>> _loadMerchantRules(Database db) async {
    final rows = await db.query(AppDbConstants.tableMerchantRules);
    return {
      for (final r in rows)
        (r[AppDbConstants.colMerchantPattern] as String):
            (r[AppDbConstants.colCategoryName] as String),
    };
  }

  Future<void> _upsertAccountBalance({
    required DatabaseExecutor db,
    required TransactionModel tx,
    required double? balance,
  }) async {
    if (balance == null || tx.accountMask == null || tx.accountMask!.isEmpty) {
      return;
    }
    final existing = await db.query(
      AppDbConstants.tableAccounts,
      columns: [AppDbConstants.colBalanceUpdatedAt],
      where: '${AppDbConstants.colAccountMask} = ?',
      whereArgs: [tx.accountMask],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final prevStr =
          existing.first[AppDbConstants.colBalanceUpdatedAt] as String?;
      final prevDate = prevStr != null ? DateTime.tryParse(prevStr) : null;
      if (prevDate != null && tx.transactionDate.isBefore(prevDate)) {
        // Never overwrite a newer reported balance with an older historical SMS.
        return;
      }
    }
    await db.insert(AppDbConstants.tableAccounts, {
      AppDbConstants.colId: const Uuid().v4(),
      AppDbConstants.colAccountMask: tx.accountMask,
      AppDbConstants.colBankName: tx.bankName,
      AppDbConstants.colLatestBalance: MoneyMath.toPaise(balance),
      AppDbConstants.colBalanceUpdatedAt: tx.transactionDate.toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> _isDuplicateTransaction(
    DatabaseExecutor db,
    TransactionModel tx,
  ) async {
    final amountPaise = MoneyMath.toPaise(tx.amount);
    if (tx.smsHash != null) {
      final byHash = await db.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where: '${AppDbConstants.colSmsHash} = ?',
        whereArgs: [tx.smsHash],
        limit: 1,
      );
      if (byHash.isNotEmpty) return true;
    }

    if (tx.referenceNumber != null && tx.referenceNumber!.isNotEmpty) {
      final byRef = await db.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where:
            '${AppDbConstants.colReferenceNumber} = ? AND ${AppDbConstants.colAmount} = ? AND ${AppDbConstants.colType} = ?',
        whereArgs: [tx.referenceNumber, amountPaise, tx.type],
        limit: 1,
      );
      if (byRef.isNotEmpty) return true;
    }

    if (tx.originalSms != null && tx.originalSms!.isNotEmpty) {
      final windowStart = tx.transactionDate
          .subtract(const Duration(seconds: 60))
          .toIso8601String();
      final windowEnd = tx.transactionDate
          .add(const Duration(seconds: 60))
          .toIso8601String();
      final byWindow = await db.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where:
            '${AppDbConstants.colOriginalSms} = ? AND ${AppDbConstants.colAmount} = ? AND ${AppDbConstants.colTransactionDate} >= ? AND ${AppDbConstants.colTransactionDate} <= ?',
        whereArgs: [tx.originalSms, amountPaise, windowStart, windowEnd],
        limit: 1,
      );
      if (byWindow.isNotEmpty) return true;
    }

    return false;
  }

  Future<({TransactionModel? savedTx, bool isDuplicate})> _persistOutcome(
    Database db,
    ParsedSmsOutcome outcome,
  ) async {
    final tx = outcome.transaction;
    if (tx == null) {
      await db.insert(AppDbConstants.tableSmsLogs, outcome.log.toMap());
      return (savedTx: null, isDuplicate: false);
    }

    return db.transaction((txn) async {
      final dup = await _isDuplicateTransaction(txn, tx);
      if (dup) {
        await txn.insert(
          AppDbConstants.tableSmsLogs,
          SmsLogModel(
            senderId: outcome.log.senderId,
            body: outcome.log.body,
            receivedAt: outcome.log.receivedAt,
            status: AppConstants.smsStatusDuplicate,
            parsedAmount: outcome.log.parsedAmount,
            parsedMerchant: outcome.log.parsedMerchant,
            failureReason: 'Already recorded transaction',
            createdAt: DateTime.now(),
          ).toMap(),
        );
        return (savedTx: null, isDuplicate: true);
      }

      final insertedId = await txn.insert(
        AppDbConstants.tableTransactions,
        tx.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (insertedId <= 0) {
        return (savedTx: null, isDuplicate: true);
      }

      final savedTx = tx;
      await _upsertAccountBalance(
        db: txn,
        tx: savedTx,
        balance: outcome.availableBalance,
      );
      await txn.insert(AppDbConstants.tableSmsLogs, outcome.log.toMap());
      return (savedTx: savedTx, isDuplicate: false);
    });
  }

  /// Scans device SMS inbox, parses financial messages locally,
  /// deduplicates reliably, updates account balances, and saves to SQLite.
  Future<SmsScanResult> scanSmsInbox({
    bool useFallbackIfEmpty = false,
    bool incremental = false,
    DateTime? since,
    void Function(int processed, int total, int detected)? onProgress,
  }) async {
    return _withSyncLock(() async {
      try {
        final db = await AppDatabase().database;
        final sinceMs =
            since?.millisecondsSinceEpoch ??
            (incremental ? AppSp.lastScanTime?.millisecondsSinceEpoch : null);

        final rawMessages = await _smsChannel.readInboxMessages(
          limit: 5000,
          sinceMs: sinceMs,
        );
        final messages = rawMessages.isNotEmpty
            ? rawMessages
            : (useFallbackIfEmpty
                  ? SmsParserEngine.sampleInboxBatch()
                  : const <RawSmsMessage>[]);

        final catRows = await db.query(AppDbConstants.tableCategories);
        final categories = catRows.map(CategoryModel.fromMap).toList();
        final senderRows = await db.query(AppDbConstants.tableBankSenders);
        final senders = senderRows.map(BankSenderModel.fromMap).toList();
        final merchantRules = await _loadMerchantRules(db);

        int detected = 0;
        int ignored = 0;
        int unrecognized = 0;
        int duplicate = 0;
        final addedTransactions = <TransactionModel>[];

        final detectTransfers = AppSp.detectTransfers;
        final detectRefunds = AppSp.detectRefunds;
        final total = messages.length;

        for (int i = 0; i < total; i++) {
          final msg = messages[i];
          final outcome = SmsParserEngine.parse(
            sms: msg,
            enabledSenders: senders,
            categories: categories,
            merchantRules: merchantRules,
            detectTransfers: detectTransfers,
            detectRefunds: detectRefunds,
          );

          final persisted = await _persistOutcome(db, outcome);
          if (persisted.savedTx != null) {
            detected++;
            addedTransactions.add(persisted.savedTx!);
          } else if (persisted.isDuplicate) {
            duplicate++;
          } else if (outcome.log.status == AppConstants.smsStatusIgnored) {
            ignored++;
          } else {
            unrecognized++;
          }

          onProgress?.call(i + 1, total, detected);
        }

        await AppSp.setLastScanTime(DateTime.now());

        return SmsScanResult(
          analyzedCount: total,
          detectedCount: detected,
          ignoredCount: ignored,
          unrecognizedCount: unrecognized,
          duplicateCount: duplicate,
          newlyAddedTransactions: addedTransactions,
        );
      } catch (e) {
        throw LocalException('SMS scan could not complete', cause: e);
      }
    });
  }

  /// Processes a single live incoming SMS from Android BroadcastReceiver.
  Future<TransactionModel?> processIncomingSms(RawSmsMessage msg) async {
    return _withSyncLock(() async {
      try {
        final db = await AppDatabase().database;
        final catRows = await db.query(AppDbConstants.tableCategories);
        final categories = catRows.map(CategoryModel.fromMap).toList();
        final senderRows = await db.query(AppDbConstants.tableBankSenders);
        final senders = senderRows.map(BankSenderModel.fromMap).toList();
        final merchantRules = await _loadMerchantRules(db);

        final outcome = SmsParserEngine.parse(
          sms: msg,
          enabledSenders: senders,
          categories: categories,
          merchantRules: merchantRules,
          detectTransfers: AppSp.detectTransfers,
          detectRefunds: AppSp.detectRefunds,
        );

        final persisted = await _persistOutcome(db, outcome);
        if (persisted.savedTx != null) {
          await AppSp.setLastScanTime(DateTime.now());
          final savedTx = persisted.savedTx!;
          final isIncome = savedTx.type == AppConstants.typeIncome || savedTx.type == AppConstants.typeRefund;
          final actionText = isIncome ? 'credited' : 'debited';
          final amountStr = CommonMethods.formatCurrency(savedTx.amount);
          _smsChannel.showNotification(
            title: savedTx.categoryName,
            message: '$amountStr $actionText',
          );
        }
        return persisted.savedTx;
      } catch (_) {
        return null;
      }
    });
  }

  /// Parses and optionally saves a custom SMS message entered by the user.
  Future<ParsedSmsOutcome> testAndSaveCustomSms({
    required String sender,
    required String body,
    required bool saveIfValid,
  }) async {
    return _withSyncLock(() async {
      try {
        final db = await AppDatabase().database;
        final catRows = await db.query(AppDbConstants.tableCategories);
        final categories = catRows.map(CategoryModel.fromMap).toList();
        final senderRows = await db.query(AppDbConstants.tableBankSenders);
        final senders = senderRows.map(BankSenderModel.fromMap).toList();
        final merchantRules = await _loadMerchantRules(db);

        final outcome = SmsParserEngine.parse(
          sms: RawSmsMessage(
            id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
            sender: sender.trim().isEmpty ? 'AD-HDFCBK' : sender.trim(),
            body: body.trim(),
            receivedAt: DateTime.now(),
          ),
          enabledSenders: senders,
          categories: categories,
          merchantRules: merchantRules,
          detectTransfers: AppSp.detectTransfers,
          detectRefunds: AppSp.detectRefunds,
        );

        if (saveIfValid && outcome.transaction != null) {
          await _persistOutcome(db, outcome);
        }
        return outcome;
      } catch (e) {
        throw LocalException('Unable to parse custom SMS', cause: e);
      }
    });
  }
}
