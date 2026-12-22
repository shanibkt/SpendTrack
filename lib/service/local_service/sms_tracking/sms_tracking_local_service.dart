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
      final hasNotifPermission = permStatus == SmsPermissionStatus.unavailable
          ? true
          : await _smsChannel.checkNotificationPermission();

      return SmsTrackingOverview(
        autoTrackingEnabled: AppSp.isAutoTrackingEnabled,
        hasSmsPermission: hasPermission,
        hasNotificationPermission: hasNotifPermission,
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

  Future<bool> requestNotificationPermission() =>
      _smsChannel.requestNotificationPermission();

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

    // Fallback for imported (CSV/JSON) or manual entries that lack smsHash/originalSms.
    // CSV timestamps only have minute precision (HH:mm:00), so match within ±2 minutes
    // on exact amount and compatible direction (debit vs credit).
    final importedWindowStart = tx.transactionDate
        .subtract(const Duration(minutes: 2))
        .toIso8601String();
    final importedWindowEnd = tx.transactionDate
        .add(const Duration(minutes: 2))
        .toIso8601String();
    final compatibleTypes = _compatibleDedupeTypes(tx.type);
    final typePlaceholders = List.filled(compatibleTypes.length, '?').join(', ');
    final byImported = await db.query(
      AppDbConstants.tableTransactions,
      columns: [AppDbConstants.colId, AppDbConstants.colBankName],
      where:
          '${AppDbConstants.colSmsHash} IS NULL AND '
          '(${AppDbConstants.colOriginalSms} IS NULL OR ${AppDbConstants.colOriginalSms} = \'\') AND '
          '${AppDbConstants.colAmount} = ? AND '
          '${AppDbConstants.colType} IN ($typePlaceholders) AND '
          '${AppDbConstants.colTransactionDate} >= ? AND '
          '${AppDbConstants.colTransactionDate} <= ?',
      whereArgs: [
        amountPaise,
        ...compatibleTypes,
        importedWindowStart,
        importedWindowEnd,
      ],
    );
    for (final row in byImported) {
      final existingBank = (row[AppDbConstants.colBankName] as String?)
          ?.trim()
          .toLowerCase();
      final incomingBank = tx.bankName?.trim().toLowerCase();
      if (existingBank != null &&
          existingBank.isNotEmpty &&
          incomingBank != null &&
          incomingBank.isNotEmpty &&
          !existingBank.contains(incomingBank) &&
          !incomingBank.contains(existingBank)) {
        continue;
      }
      return true;
    }

    return false;
  }

  List<String> _compatibleDedupeTypes(String type) {
    if (type == AppConstants.typeExpense || type == AppConstants.typeTransfer) {
      return const [AppConstants.typeExpense, AppConstants.typeTransfer];
    }
    if (type == AppConstants.typeIncome || type == AppConstants.typeRefund) {
      return const [AppConstants.typeIncome, AppConstants.typeRefund];
    }
    return [type];
  }

  Future<void> _insertSmsLogIfNew(
    DatabaseExecutor db,
    SmsLogModel log,
  ) async {
    final existing = await db.query(
      AppDbConstants.tableSmsLogs,
      columns: [AppDbConstants.colId],
      where:
          '${AppDbConstants.colSenderId} = ? AND ${AppDbConstants.colBody} = ? AND ${AppDbConstants.colReceivedAt} = ?',
      whereArgs: [
        log.senderId,
        log.body,
        log.receivedAt.toIso8601String(),
      ],
      limit: 1,
    );
    if (existing.isEmpty) {
      await db.insert(AppDbConstants.tableSmsLogs, log.toMap());
    }
  }

  Future<({TransactionModel? savedTx, bool isDuplicate})> _persistOutcomeInExecutor(
    DatabaseExecutor db,
    ParsedSmsOutcome outcome,
  ) async {
    final tx = outcome.transaction;
    if (tx == null) {
      await _insertSmsLogIfNew(db, outcome.log);
      return (savedTx: null, isDuplicate: false);
    }

    final dup = await _isDuplicateTransaction(db, tx);
    if (dup) {
      await _insertSmsLogIfNew(
        db,
        SmsLogModel(
          senderId: outcome.log.senderId,
          body: outcome.log.body,
          receivedAt: outcome.log.receivedAt,
          status: AppConstants.smsStatusDuplicate,
          parsedAmount: outcome.log.parsedAmount,
          parsedMerchant: outcome.log.parsedMerchant,
          failureReason: 'Already recorded transaction',
          createdAt: DateTime.now(),
        ),
      );
      return (savedTx: null, isDuplicate: true);
    }

    final insertedId = await db.insert(
      AppDbConstants.tableTransactions,
      tx.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (insertedId <= 0) {
      return (savedTx: null, isDuplicate: true);
    }

    final savedTx = tx;
    await _upsertAccountBalance(
      db: db,
      tx: savedTx,
      balance: outcome.availableBalance,
    );
    await db.insert(AppDbConstants.tableSmsLogs, outcome.log.toMap());
    return (savedTx: savedTx, isDuplicate: false);
  }

  Future<({TransactionModel? savedTx, bool isDuplicate})> _persistOutcome(
    Database db,
    ParsedSmsOutcome outcome,
  ) async {
    if (outcome.transaction == null) {
      return _persistOutcomeInExecutor(db, outcome);
    }
    return db.transaction((txn) => _persistOutcomeInExecutor(txn, outcome));
  }

  /// Scans device SMS inbox, parses financial messages locally,
  /// deduplicates reliably, updates account balances, and saves to SQLite.
  ///
  /// When [scanAll] is `true`, paginates through the entire SMS inbox without
  /// any message-count or date cap.
  Future<SmsScanResult> scanSmsInbox({
    bool useFallbackIfEmpty = false,
    bool incremental = false,
    bool scanAll = false,
    DateTime? since,
    void Function(int processed, int total, int detected)? onProgress,
  }) async {
    return _withSyncLock(() async {
      try {
        final db = await AppDatabase().database;
        final rawSinceMs = scanAll
            ? null
            : (since?.millisecondsSinceEpoch ??
                  (incremental
                      ? AppSp.lastScanTime?.millisecondsSinceEpoch
                      : null));
        final sinceMs = (rawSinceMs != null && incremental && since == null)
            ? (rawSinceMs - const Duration(minutes: 2).inMilliseconds)
                  .clamp(0, rawSinceMs)
            : rawSinceMs;

        final catRows = await db.query(AppDbConstants.tableCategories);
        final categories = catRows.map(CategoryModel.fromMap).toList();
        final senderRows = await db.query(AppDbConstants.tableBankSenders);
        final senders = senderRows.map(BankSenderModel.fromMap).toList();
        final merchantRules = await _loadMerchantRules(db);

        int detected = 0;
        int ignored = 0;
        int unrecognized = 0;
        int duplicate = 0;
        int analyzedCount = 0;
        final addedTransactions = <TransactionModel>[];

        final detectTransfers = AppSp.detectTransfers;
        final detectRefunds = AppSp.detectRefunds;

        Future<void> processMessagesBatch(
          List<RawSmsMessage> batch,
          int overallTotal,
        ) async {
          if (batch.isEmpty) return;
          await db.transaction((txn) async {
            for (final msg in batch) {
              final outcome = SmsParserEngine.parse(
                sms: msg,
                enabledSenders: senders,
                categories: categories,
                merchantRules: merchantRules,
                detectTransfers: detectTransfers,
                detectRefunds: detectRefunds,
              );

              final persisted = await _persistOutcomeInExecutor(txn, outcome);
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

              analyzedCount++;
              onProgress?.call(
                analyzedCount,
                overallTotal > analyzedCount ? overallTotal : analyzedCount,
                detected,
              );
            }
          });
        }

        if (scanAll) {
          int offset = 0;
          bool usedFallback = false;
          while (true) {
            final page = await _smsChannel.readInboxPage(
              pageSize: 400,
              offset: offset,
              sinceMs: null,
            );
            if (page.messages.isEmpty && !page.hasMore && offset == 0) {
              if (useFallbackIfEmpty) {
                usedFallback = true;
              }
              break;
            }
            await processMessagesBatch(page.messages, page.totalCount);
            if (!page.hasMore || page.nextOffset <= offset) break;
            offset = page.nextOffset;
          }
          if (usedFallback) {
            final fallback = SmsParserEngine.sampleInboxBatch();
            await processMessagesBatch(fallback, fallback.length);
          }
        } else {
          final rawMessages = await _smsChannel.readInboxMessages(
            limit: 5000,
            sinceMs: sinceMs,
          );
          final messages = rawMessages.isNotEmpty
              ? rawMessages
              : (useFallbackIfEmpty
                    ? SmsParserEngine.sampleInboxBatch()
                    : const <RawSmsMessage>[]);
          await processMessagesBatch(messages, messages.length);
        }

        await AppSp.setLastScanTime(DateTime.now());

        return SmsScanResult(
          analyzedCount: analyzedCount,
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
          if (!msg.notificationShown) {
            final savedTx = persisted.savedTx!;
            final isIncome =
                savedTx.type == AppConstants.typeIncome ||
                savedTx.type == AppConstants.typeRefund;
            final actionText = isIncome ? 'credited' : 'debited';
            final amountStr = CommonMethods.formatCurrency(savedTx.amount);
            _smsChannel.showNotification(
              title: savedTx.merchant,
              message: '$amountStr $actionText',
            );
          }
        }
        return persisted.savedTx;
      } catch (_) {
        return null;
      }
    });
  }

  /// Drains any live SMS queued by SmsBroadcastReceiver while the app was closed.
  Future<List<TransactionModel>> syncPendingIncomingSms() async {
    final pending = await _smsChannel.drainPendingSms();
    if (pending.isEmpty) return const [];
    final added = <TransactionModel>[];
    for (final msg in pending) {
      final saved = await processIncomingSms(msg);
      if (saved != null) {
        added.add(saved);
      }
    }
    return added;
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
