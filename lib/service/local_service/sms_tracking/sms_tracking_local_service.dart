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
            parsed += cnt;
            break;
          case AppConstants.smsStatusLinked:
            // Linked entries attach SMS metadata onto already-existing rows
            // (counted via smsTxCount when source is SMS), so do not double-count.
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

  Future<({Set<String> smsIds, Set<String> smsHashes})> _loadProcessedSets(
    Database db,
  ) async {
    final rows = await db.query(
      AppDbConstants.tableProcessedSms,
      columns: [AppDbConstants.colSmsId, AppDbConstants.colSmsHash],
    );
    final ids = <String>{};
    final hashes = <String>{};
    for (final row in rows) {
      final id = row[AppDbConstants.colSmsId]?.toString();
      final hash = row[AppDbConstants.colSmsHash]?.toString();
      if (id != null && id.isNotEmpty) ids.add(id);
      if (hash != null && hash.isNotEmpty) hashes.add(hash);
    }
    return (smsIds: ids, smsHashes: hashes);
  }

  Future<bool> _isAlreadyProcessed(
    DatabaseExecutor db, {
    required String? smsId,
    required String smsHash,
  }) async {
    if (smsId != null && smsId.isNotEmpty) {
      final byId = await db.query(
        AppDbConstants.tableProcessedSms,
        columns: [AppDbConstants.colId],
        where: '${AppDbConstants.colSmsId} = ?',
        whereArgs: [smsId],
        limit: 1,
      );
      if (byId.isNotEmpty) return true;
    }
    final byHash = await db.query(
      AppDbConstants.tableProcessedSms,
      columns: [AppDbConstants.colId],
      where: '${AppDbConstants.colSmsHash} = ?',
      whereArgs: [smsHash],
      limit: 1,
    );
    return byHash.isNotEmpty;
  }

  Future<void> _recordProcessedSms(
    DatabaseExecutor db, {
    required String? smsId,
    required String smsHash,
    required String bodyFingerprint,
    required DateTime receivedAt,
    required String status,
    String? transactionId,
  }) async {
    final persistId = SmsParserEngine.persistableSmsId(smsId);
    final existingById = persistId != null
        ? await db.query(
            AppDbConstants.tableProcessedSms,
            columns: [AppDbConstants.colId, AppDbConstants.colSmsHash],
            where: '${AppDbConstants.colSmsId} = ?',
            whereArgs: [persistId],
            limit: 1,
          )
        : const <Map<String, Object?>>[];
    final existingByHash = await db.query(
      AppDbConstants.tableProcessedSms,
      columns: [AppDbConstants.colId, AppDbConstants.colSmsId],
      where: '${AppDbConstants.colSmsHash} = ?',
      whereArgs: [smsHash],
      limit: 1,
    );

    if (existingById.isNotEmpty && existingByHash.isNotEmpty) {
      return;
    }
    if (existingByHash.isNotEmpty && persistId != null) {
      final hashRow = existingByHash.first;
      final rowSmsId = hashRow[AppDbConstants.colSmsId]?.toString();
      if (rowSmsId == null || rowSmsId.isEmpty) {
        await db.update(
          AppDbConstants.tableProcessedSms,
          {AppDbConstants.colSmsId: persistId},
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [hashRow[AppDbConstants.colId]],
        );
        return;
      }
    }
    if (existingById.isNotEmpty) {
      final idRow = existingById.first;
      final rowHash = idRow[AppDbConstants.colSmsHash]?.toString();
      if (rowHash == null || rowHash.isEmpty) {
        await db.update(
          AppDbConstants.tableProcessedSms,
          {AppDbConstants.colSmsHash: smsHash},
          where: '${AppDbConstants.colId} = ?',
          whereArgs: [idRow[AppDbConstants.colId]],
        );
        return;
      }
    }

    final safeSmsId = existingById.isEmpty ? persistId : null;
    final safeHash = existingByHash.isEmpty ? smsHash : null;
    if (safeSmsId == null && safeHash == null) return;

    await db.insert(
      AppDbConstants.tableProcessedSms,
      {
        AppDbConstants.colId: const Uuid().v4(),
        AppDbConstants.colSmsId: safeSmsId,
        AppDbConstants.colSmsHash: safeHash,
        AppDbConstants.colBodyFingerprint: bodyFingerprint,
        AppDbConstants.colReceivedAtMs: receivedAt.millisecondsSinceEpoch,
        AppDbConstants.colStatus: status,
        AppDbConstants.colTransactionId: transactionId,
        AppDbConstants.colCreatedAt: DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<_TxMatch?> _matchExistingTransaction(
    DatabaseExecutor db,
    TransactionModel tx,
  ) async {
    final amountPaise = MoneyMath.toPaise(tx.amount);
    final txDateMs = tx.transactionDate.millisecondsSinceEpoch;
    final incomingNormBody = SmsParserEngine.normalizeBody(
      tx.originalSms ?? '',
    ).toLowerCase();
    final incomingHasRealId =
        tx.smsId != null && !SmsParserEngine.isSyntheticSmsId(tx.smsId);

    _TxMatch toMatch(Map<String, Object?> row, {required bool forceLink}) {
      final existingSmsId = row[AppDbConstants.colSmsId]?.toString();
      final existingHash = row[AppDbConstants.colSmsHash]?.toString();
      final existingOrig = row[AppDbConstants.colOriginalSms]?.toString();
      final existingSender = row[AppDbConstants.colSmsSender]?.toString();
      final existingRef = row[AppDbConstants.colReferenceNumber]?.toString();
      final needsUpgrade =
          forceLink ||
          existingSmsId == null ||
          existingSmsId.isEmpty ||
          (SmsParserEngine.isSyntheticSmsId(existingSmsId) &&
              incomingHasRealId);
      return _TxMatch(
        id: row[AppDbConstants.colId].toString(),
        smsId: existingSmsId,
        smsHash: existingHash,
        originalSms: existingOrig,
        smsSender: existingSender,
        referenceNumber: existingRef,
        isLink: needsUpgrade,
      );
    }

    const matchCols = [
      AppDbConstants.colId,
      AppDbConstants.colSmsId,
      AppDbConstants.colSmsHash,
      AppDbConstants.colOriginalSms,
      AppDbConstants.colSmsSender,
      AppDbConstants.colReferenceNumber,
      AppDbConstants.colBankName,
      AppDbConstants.colAccountMask,
      AppDbConstants.colDetectionSource,
      AppDbConstants.colPaymentMethod,
      AppDbConstants.colTransactionDate,
      AppDbConstants.colTxDateMs,
    ];

    // Tier 1: Exact Android/live sms_id
    if (tx.smsId != null && tx.smsId!.isNotEmpty) {
      final byId = await db.query(
        AppDbConstants.tableTransactions,
        columns: matchCols,
        where: '${AppDbConstants.colSmsId} = ?',
        whereArgs: [tx.smsId],
        limit: 1,
      );
      if (byId.isNotEmpty) {
        return toMatch(byId.first, forceLink: false);
      }
    }

    // Tier 2: Exact normalized sms_hash
    if (tx.smsHash != null && tx.smsHash!.isNotEmpty) {
      final byHash = await db.query(
        AppDbConstants.tableTransactions,
        columns: matchCols,
        where: '${AppDbConstants.colSmsHash} = ?',
        whereArgs: [tx.smsHash],
        limit: 1,
      );
      if (byHash.isNotEmpty) {
        return toMatch(byHash.first, forceLink: false);
      }
    }

    final compatibleTypes = SmsParserEngine.compatibleDedupeTypes(tx.type);
    final typePlaceholders = List.filled(compatibleTypes.length, '?').join(', ');

    // Tier 3: Normalized reference number + amount + compatible direction
    if (tx.referenceNumber != null && tx.referenceNumber!.isNotEmpty) {
      final byRef = await db.query(
        AppDbConstants.tableTransactions,
        columns: matchCols,
        where:
            'UPPER(${AppDbConstants.colReferenceNumber}) = ? AND '
            '${AppDbConstants.colAmount} = ? AND '
            '${AppDbConstants.colType} IN ($typePlaceholders)',
        whereArgs: [
          tx.referenceNumber!.trim().toUpperCase(),
          amountPaise,
          ...compatibleTypes,
        ],
        limit: 1,
      );
      if (byRef.isNotEmpty) {
        return toMatch(byRef.first, forceLink: false);
      }
    }

    // Query window covering ±2 hours AND the entire local calendar day
    // (to support delayed SMS and time-less CSV rows stored at 00:00:00).
    const bodyWindowMs = 10 * 60 * 1000;
    const importedWindowMs = 15 * 60 * 1000;
    const extendedImportedWindowMs = 2 * 60 * 60 * 1000;
    const manualNoBankWindowMs = 2 * 60 * 1000;

    final localDt = tx.transactionDate;
    final dayStartMs = DateTime(
      localDt.year,
      localDt.month,
      localDt.day,
    ).millisecondsSinceEpoch;
    final dayEndMs = DateTime(
      localDt.year,
      localDt.month,
      localDt.day,
      23,
      59,
      59,
      999,
    ).millisecondsSinceEpoch;

    final queryStartMs = (txDateMs - extendedImportedWindowMs) < dayStartMs
        ? (txDateMs - extendedImportedWindowMs)
        : dayStartMs;
    final queryEndMs = (txDateMs + extendedImportedWindowMs) > dayEndMs
        ? (txDateMs + extendedImportedWindowMs)
        : dayEndMs;

    final candidates = await db.query(
      AppDbConstants.tableTransactions,
      columns: matchCols,
      where:
          '${AppDbConstants.colAmount} = ? AND '
          '${AppDbConstants.colType} IN ($typePlaceholders) AND '
          '${AppDbConstants.colTxDateMs} >= ? AND '
          '${AppDbConstants.colTxDateMs} <= ?',
      whereArgs: [
        amountPaise,
        ...compatibleTypes,
        queryStartMs,
        queryEndMs,
      ],
    );

    int rowDateMs(Map<String, Object?> row) {
      final rawMs = row[AppDbConstants.colTxDateMs];
      if (rawMs is num) return rawMs.toInt();
      final parsed = DateTime.tryParse(
        row[AppDbConstants.colTransactionDate]?.toString() ?? '',
      );
      return parsed?.millisecondsSinceEpoch ?? 0;
    }

    // Tier 4: Live-to-inbox & carrier-duplicate reconciliation by normalized body
    // within ±10 minutes (handles hour-boundary and SMSC-vs-inbox clock skew).
    if (incomingNormBody.isNotEmpty) {
      for (final row in candidates) {
        final diffMs = (rowDateMs(row) - txDateMs).abs();
        if (diffMs > bodyWindowMs) continue;
        final existingOrig = SmsParserEngine.normalizeBody(
          row[AppDbConstants.colOriginalSms]?.toString() ?? '',
        ).toLowerCase();
        if (existingOrig.isEmpty || existingOrig != incomingNormBody) continue;
        final existingBank = row[AppDbConstants.colBankName]?.toString();
        if (!SmsParserEngine.banksAreCompatible(existingBank, tx.bankName)) {
          continue;
        }
        return toMatch(row, forceLink: false);
      }
    }

    // Tier 5: Imported / Exported / Unlinked row matching (link, never override).
    // Two-pass window: ±15 min high-confidence first, then ±2 hours for delayed SMS.
    final importMinMs = AppSp.importedCsvMinMs;
    final importMaxMs = AppSp.importedCsvMaxMs;
    final inImportedRange =
        importMinMs != null &&
        importMaxMs != null &&
        txDateMs >= importMinMs &&
        txDateMs <= importMaxMs;

    _TxMatch? pickCandidate({required int maxWindowMs}) {
      Map<String, Object?>? bestRow;
      int bestScore = 1 << 30;
      int bestDiffMs = 1 << 30;

      for (final row in candidates) {
        final existingSmsId = row[AppDbConstants.colSmsId]?.toString();
        if (existingSmsId != null &&
            existingSmsId.isNotEmpty &&
            !SmsParserEngine.isSyntheticSmsId(existingSmsId) &&
            existingSmsId != tx.smsId) {
          // Already linked to a different real inbox SMS.
          continue;
        }

        final existingOrig = SmsParserEngine.normalizeBody(
          row[AppDbConstants.colOriginalSms]?.toString() ?? '',
        ).toLowerCase();
        if (existingOrig.isNotEmpty &&
            incomingNormBody.isNotEmpty &&
            existingOrig != incomingNormBody) {
          // Already belongs to a different SMS body.
          continue;
        }

        final existingAccount = row[AppDbConstants.colAccountMask]?.toString();
        if (!SmsParserEngine.accountsAreCompatible(
          existingAccount,
          tx.accountMask,
        )) {
          continue;
        }
        final existingDigits = SmsParserEngine.extractAccountDigits(
          existingAccount,
        );
        final incomingDigits = SmsParserEngine.extractAccountDigits(
          tx.accountMask,
        );
        final exactAccountDigitsMatch =
            existingDigits != null &&
            incomingDigits != null &&
            SmsParserEngine.accountsAreCompatible(
              existingAccount,
              tx.accountMask,
            );

        final existingBank = row[AppDbConstants.colBankName]?.toString();
        if (!SmsParserEngine.banksAreCompatible(existingBank, tx.bankName)) {
          // Inside an imported CSV range, allow linking on exact account digits
          // even when the CSV used an unknown custom bank label.
          if (!(inImportedRange && exactAccountDigitsMatch)) {
            continue;
          }
        }

        final existingMs = rowDateMs(row);
        final existingDt = DateTime.fromMillisecondsSinceEpoch(existingMs);
        final diffMs = (existingMs - txDateMs).abs();
        final isMidnightRow =
            existingDt.hour == 0 &&
            existingDt.minute == 0 &&
            existingDt.second == 0 &&
            existingDt.millisecond == 0;
        final existingSource =
            row[AppDbConstants.colDetectionSource]?.toString() ?? '';
        final existingMethod =
            (row[AppDbConstants.colPaymentMethod]?.toString() ?? '')
                .trim()
                .toLowerCase();
        final isCashMethod = existingMethod == 'cash';
        final hasBankOrAccount =
            (existingBank != null && existingBank.trim().isNotEmpty) ||
            (existingAccount != null && existingAccount.trim().isNotEmpty);
        final isLinkableNonCash =
            existingMethod.isNotEmpty && !isCashMethod;

        if (isMidnightRow) {
          final sameDay =
              existingDt.year == localDt.year &&
              existingDt.month == localDt.month &&
              existingDt.day == localDt.day;
          if (!sameDay ||
              (existingSource != AppConstants.sourceSms &&
                  !hasBankOrAccount &&
                  !isLinkableNonCash)) {
            continue;
          }
        } else if (existingSource == AppConstants.sourceManual &&
            !hasBankOrAccount) {
          if (isCashMethod) {
            continue;
          }
          final manualLimit = isLinkableNonCash
              ? maxWindowMs
              : manualNoBankWindowMs;
          if (diffMs > manualLimit) continue;
        } else {
          if (diffMs > maxWindowMs) continue;
        }

        // Rank candidates: prefer matching bank + account + non-midnight proximity.
        int score = 0;
        if (SmsParserEngine.canonicalBankKey(existingBank) != null &&
            SmsParserEngine.canonicalBankKey(existingBank) ==
                SmsParserEngine.canonicalBankKey(tx.bankName)) {
          score -= 100;
        }
        if (exactAccountDigitsMatch) {
          score -= 100;
        }
        if (!isMidnightRow) {
          score -= 20;
        }

        if (bestRow == null ||
            score < bestScore ||
            (score == bestScore && diffMs < bestDiffMs)) {
          bestRow = row;
          bestScore = score;
          bestDiffMs = diffMs;
        }
      }

      return bestRow != null ? toMatch(bestRow, forceLink: true) : null;
    }

    return pickCandidate(maxWindowMs: importedWindowMs) ??
        pickCandidate(maxWindowMs: extendedImportedWindowMs);
  }

  Future<void> _backfillSmsMetadata(
    DatabaseExecutor db, {
    required _TxMatch match,
    required TransactionModel incomingTx,
  }) async {
    final updates = <String, Object?>{};
    final incomingHasRealId =
        incomingTx.smsId != null &&
        !SmsParserEngine.isSyntheticSmsId(incomingTx.smsId);

    if (incomingTx.smsId != null &&
        incomingTx.smsId!.isNotEmpty &&
        (match.smsId == null ||
            match.smsId!.isEmpty ||
            (SmsParserEngine.isSyntheticSmsId(match.smsId) &&
                incomingHasRealId))) {
      final conflict = await db.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where:
            '${AppDbConstants.colSmsId} = ? AND ${AppDbConstants.colId} != ?',
        whereArgs: [incomingTx.smsId, match.id],
        limit: 1,
      );
      if (conflict.isEmpty) {
        updates[AppDbConstants.colSmsId] = incomingTx.smsId;
      }
    }

    if (incomingTx.smsHash != null &&
        incomingTx.smsHash!.isNotEmpty &&
        (match.smsHash == null || match.smsHash!.isEmpty)) {
      final conflict = await db.query(
        AppDbConstants.tableTransactions,
        columns: [AppDbConstants.colId],
        where:
            '${AppDbConstants.colSmsHash} = ? AND ${AppDbConstants.colId} != ?',
        whereArgs: [incomingTx.smsHash, match.id],
        limit: 1,
      );
      if (conflict.isEmpty) {
        updates[AppDbConstants.colSmsHash] = incomingTx.smsHash;
      }
    }

    if (incomingTx.originalSms != null &&
        incomingTx.originalSms!.isNotEmpty &&
        (match.originalSms == null || match.originalSms!.isEmpty)) {
      updates[AppDbConstants.colOriginalSms] = incomingTx.originalSms;
    }

    if (incomingTx.smsSender != null &&
        incomingTx.smsSender!.isNotEmpty &&
        (match.smsSender == null || match.smsSender!.isEmpty)) {
      updates[AppDbConstants.colSmsSender] = incomingTx.smsSender;
    }

    if (incomingTx.referenceNumber != null &&
        incomingTx.referenceNumber!.isNotEmpty &&
        (match.referenceNumber == null || match.referenceNumber!.isEmpty)) {
      updates[AppDbConstants.colReferenceNumber] = incomingTx.referenceNumber;
    }

    if (updates.isNotEmpty) {
      await db.update(
        AppDbConstants.tableTransactions,
        updates,
        where: '${AppDbConstants.colId} = ?',
        whereArgs: [match.id],
      );
    }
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

  Future<({TransactionModel? savedTx, bool isDuplicate, bool isLinked})>
  _persistOutcomeInExecutor(
    DatabaseExecutor db,
    ParsedSmsOutcome outcome, {
    required RawSmsMessage rawSms,
    required String smsHash,
    required String bodyFingerprint,
  }) async {
    final tx = outcome.transaction;
    if (tx == null) {
      await _recordProcessedSms(
        db,
        smsId: rawSms.id,
        smsHash: smsHash,
        bodyFingerprint: bodyFingerprint,
        receivedAt: rawSms.receivedAt,
        status: outcome.log.status,
      );
      await _insertSmsLogIfNew(db, outcome.log);
      return (savedTx: null, isDuplicate: false, isLinked: false);
    }

    final match = await _matchExistingTransaction(db, tx);
    if (match != null) {
      // Link missing/synthetic SMS metadata onto the existing row without
      // overriding its curated category, merchant, amount, date, or notes.
      await _backfillSmsMetadata(db, match: match, incomingTx: tx);
      final logStatus = match.isLink
          ? AppConstants.smsStatusLinked
          : AppConstants.smsStatusDuplicate;
      await _recordProcessedSms(
        db,
        smsId: rawSms.id,
        smsHash: smsHash,
        bodyFingerprint: bodyFingerprint,
        receivedAt: rawSms.receivedAt,
        status: logStatus,
        transactionId: match.id,
      );
      await _insertSmsLogIfNew(
        db,
        SmsLogModel(
          senderId: outcome.log.senderId,
          body: outcome.log.body,
          receivedAt: outcome.log.receivedAt,
          status: logStatus,
          parsedAmount: outcome.log.parsedAmount,
          parsedMerchant: outcome.log.parsedMerchant,
          failureReason: match.isLink
              ? 'Linked to existing imported transaction'
              : 'Already recorded transaction',
          createdAt: DateTime.now(),
        ),
      );
      return (savedTx: null, isDuplicate: true, isLinked: match.isLink);
    }

    // Protect omitted/deleted rows inside a plain 10-column CSV replacement range
    // from silently reappearing during a full/overlap scan.
    final importMinMs = AppSp.importedCsvMinMs;
    final importMaxMs = AppSp.importedCsvMaxMs;
    final rawMs = rawSms.receivedAt.millisecondsSinceEpoch;
    if (importMinMs != null &&
        importMaxMs != null &&
        rawMs >= importMinMs &&
        rawMs <= importMaxMs) {
      await _recordProcessedSms(
        db,
        smsId: rawSms.id,
        smsHash: smsHash,
        bodyFingerprint: bodyFingerprint,
        receivedAt: rawSms.receivedAt,
        status: AppConstants.smsStatusIgnored,
      );
      await _insertSmsLogIfNew(
        db,
        SmsLogModel(
          senderId: outcome.log.senderId,
          body: outcome.log.body,
          receivedAt: rawSms.receivedAt,
          status: AppConstants.smsStatusIgnored,
          parsedAmount: outcome.log.parsedAmount,
          parsedMerchant: outcome.log.parsedMerchant,
          failureReason: 'Inside imported CSV date range',
          createdAt: DateTime.now(),
        ),
      );
      return (savedTx: null, isDuplicate: false, isLinked: false);
    }

    final txMap = tx.toMap();
    final savedId = txMap[AppDbConstants.colId] as String;
    final insertedRowId = await db.insert(
      AppDbConstants.tableTransactions,
      txMap,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    if (insertedRowId <= 0) {
      await _recordProcessedSms(
        db,
        smsId: rawSms.id,
        smsHash: smsHash,
        bodyFingerprint: bodyFingerprint,
        receivedAt: rawSms.receivedAt,
        status: AppConstants.smsStatusDuplicate,
      );
      return (savedTx: null, isDuplicate: true, isLinked: false);
    }

    final savedTx = tx.copyWith(id: savedId);
    await _upsertAccountBalance(
      db: db,
      tx: savedTx,
      balance: outcome.availableBalance,
    );
    await _recordProcessedSms(
      db,
      smsId: rawSms.id,
      smsHash: smsHash,
      bodyFingerprint: bodyFingerprint,
      receivedAt: rawSms.receivedAt,
      status: AppConstants.smsStatusParsed,
      transactionId: savedId,
    );
    await _insertSmsLogIfNew(db, outcome.log);
    return (savedTx: savedTx, isDuplicate: false, isLinked: false);
  }

  Future<({TransactionModel? savedTx, bool isDuplicate, bool isLinked})>
  _persistOutcome(
    Database db,
    ParsedSmsOutcome outcome, {
    required RawSmsMessage rawSms,
    required String smsHash,
    required String bodyFingerprint,
  }) async {
    return db.transaction(
      (txn) => _persistOutcomeInExecutor(
        txn,
        outcome,
        rawSms: rawSms,
        smsHash: smsHash,
        bodyFingerprint: bodyFingerprint,
      ),
    );
  }

  Future<void> _advanceWatermark(DateTime dt) async {
    final prevWatermark = AppSp.smsWatermarkTime;
    if (prevWatermark == null || dt.isAfter(prevWatermark)) {
      await AppSp.setSmsWatermarkTime(dt);
    }
    final prevScan = AppSp.lastScanTime;
    if (prevScan == null || dt.isAfter(prevScan)) {
      await AppSp.setLastScanTime(dt);
    }
  }

  /// Scans device SMS inbox, skips already-read messages in O(1) via
  /// `processed_sms`, links imported/live records without overriding user edits,
  /// updates account balances for genuinely new transactions, and saves to SQLite.
  ///
  /// When [scanAll] is `true`, paginates through the entire SMS inbox without
  /// any message-count or date cap while still respecting `processed_sms`.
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
        SmsPermissionStatus permStatus = SmsPermissionStatus.unavailable;
        try {
          permStatus = await _smsChannel.checkPermission();
        } catch (_) {
          permStatus = SmsPermissionStatus.unavailable;
        }
        final watermarkBase = AppSp.smsWatermarkTime ?? AppSp.lastScanTime;
        final autoFullScan = scanAll || (since == null && watermarkBase == null);
        final rawSinceMs = autoFullScan
            ? null
            : (since?.millisecondsSinceEpoch ??
                  (incremental ? watermarkBase?.millisecondsSinceEpoch : null));
        final sinceMs = (rawSinceMs != null && incremental && since == null)
            ? (rawSinceMs - const Duration(minutes: 2).inMilliseconds)
                  .clamp(0, rawSinceMs)
            : rawSinceMs;

        final catRows = await db.query(AppDbConstants.tableCategories);
        final categories = catRows.map(CategoryModel.fromMap).toList();
        final senderRows = await db.query(AppDbConstants.tableBankSenders);
        final senders = senderRows.map(BankSenderModel.fromMap).toList();
        final merchantRules = await _loadMerchantRules(db);
        final processedSets = await _loadProcessedSets(db);
        final processedIds = processedSets.smsIds;
        final processedHashes = processedSets.smsHashes;

        int detected = 0;
        int ignored = 0;
        int unrecognized = 0;
        int duplicate = 0;
        int skippedAlreadyRead = 0;
        int linked = 0;
        int analyzedCount = 0;
        bool hadRealMessages = false;
        DateTime? latestMsgDate;
        final addedTransactions = <TransactionModel>[];

        final detectTransfers = AppSp.detectTransfers;
        final detectRefunds = AppSp.detectRefunds;

        Future<void> processMessagesBatch(
          List<RawSmsMessage> batch,
          int overallTotal,
        ) async {
          if (batch.isEmpty) return;
          // Process chronologically oldest-first so multi-message matching
          // pairs each SMS with the closest unlinked imported row deterministically.
          final sortedBatch = List<RawSmsMessage>.from(batch)
            ..sort((a, b) => a.receivedAt.compareTo(b.receivedAt));

          await db.transaction((txn) async {
            for (final msg in sortedBatch) {
              if (latestMsgDate == null ||
                  msg.receivedAt.isAfter(latestMsgDate!)) {
                latestMsgDate = msg.receivedAt;
              }
              final smsId = SmsParserEngine.persistableSmsId(msg.id);
              final smsHash = SmsParserEngine.computeSmsHash(
                msg.sender,
                msg.body,
                msg.receivedAt,
              );

              if ((smsId != null && processedIds.contains(smsId)) ||
                  processedHashes.contains(smsHash)) {
                skippedAlreadyRead++;
                analyzedCount++;
                if (analyzedCount == overallTotal ||
                    skippedAlreadyRead % 50 == 0) {
                  onProgress?.call(
                    analyzedCount,
                    overallTotal > analyzedCount ? overallTotal : analyzedCount,
                    detected,
                  );
                }
                continue;
              }

              final bodyFingerprint = SmsParserEngine.computeBodyFingerprint(
                msg.sender,
                msg.body,
              );

              final outcome = SmsParserEngine.parse(
                sms: msg,
                enabledSenders: senders,
                categories: categories,
                merchantRules: merchantRules,
                detectTransfers: detectTransfers,
                detectRefunds: detectRefunds,
              );

              final persisted = await _persistOutcomeInExecutor(
                txn,
                outcome,
                rawSms: msg,
                smsHash: smsHash,
                bodyFingerprint: bodyFingerprint,
              );
              if (smsId != null) processedIds.add(smsId);
              processedHashes.add(smsHash);

              if (persisted.savedTx != null) {
                detected++;
                addedTransactions.add(persisted.savedTx!);
              } else if (persisted.isDuplicate) {
                duplicate++;
                if (persisted.isLinked) linked++;
              } else if (outcome.transaction != null ||
                  outcome.log.status == AppConstants.smsStatusIgnored) {
                // outcome.transaction != null && !savedTx && !isDuplicate means
                // skipped safely by the imported plain-CSV date range guard.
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

        // Always paginate in chunks of 400 with no 5,000-message cap.
        // First run (no baseline) automatically scans the full inbox;
        // subsequent incremental runs pass sinceMs = watermark - 2 min.
        int offset = 0;
        bool usedFallback = false;
        while (true) {
          final page = await _smsChannel.readInboxPage(
            pageSize: 400,
            offset: offset,
            sinceMs: sinceMs,
          );
          if (page.messages.isEmpty && !page.hasMore && offset == 0) {
            if (useFallbackIfEmpty) {
              usedFallback = true;
            }
            break;
          }
          hadRealMessages = hadRealMessages || page.messages.isNotEmpty;
          await processMessagesBatch(page.messages, page.totalCount);
          if (!page.hasMore || page.nextOffset <= offset) break;
          offset = page.nextOffset;
        }
        if (usedFallback) {
          final fallback = SmsParserEngine.sampleInboxBatch();
          await processMessagesBatch(fallback, fallback.length);
        }

        // Only advance scan timestamps when we actually had permission or read SMS,
        // so empty permission-denied scans never skip unread history.
        if (hadRealMessages || permStatus == SmsPermissionStatus.granted) {
          if (latestMsgDate != null) {
            final prevWatermark = AppSp.smsWatermarkTime;
            if (prevWatermark == null ||
                latestMsgDate!.isAfter(prevWatermark)) {
              await AppSp.setSmsWatermarkTime(latestMsgDate!);
            }
          } else if (AppSp.smsWatermarkTime == null &&
              AppSp.lastScanTime != null) {
            // Preserve the prior baseline on empty incremental scans so delayed
            // messages dated before DateTime.now() are not skipped next time.
            await AppSp.setSmsWatermarkTime(AppSp.lastScanTime!);
          }
          await AppSp.setLastScanTime(DateTime.now());
        }

        return SmsScanResult(
          analyzedCount: analyzedCount,
          detectedCount: detected,
          ignoredCount: ignored,
          unrecognizedCount: unrecognized,
          duplicateCount: duplicate,
          skippedAlreadyReadCount: skippedAlreadyRead,
          linkedCount: linked,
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
        final smsId = SmsParserEngine.persistableSmsId(msg.id);
        final smsHash = SmsParserEngine.computeSmsHash(
          msg.sender,
          msg.body,
          msg.receivedAt,
        );
        if (await _isAlreadyProcessed(db, smsId: smsId, smsHash: smsHash)) {
          return null;
        }

        final catRows = await db.query(AppDbConstants.tableCategories);
        final categories = catRows.map(CategoryModel.fromMap).toList();
        final senderRows = await db.query(AppDbConstants.tableBankSenders);
        final senders = senderRows.map(BankSenderModel.fromMap).toList();
        final merchantRules = await _loadMerchantRules(db);

        final bodyFingerprint = SmsParserEngine.computeBodyFingerprint(
          msg.sender,
          msg.body,
        );

        final outcome = SmsParserEngine.parse(
          sms: msg,
          enabledSenders: senders,
          categories: categories,
          merchantRules: merchantRules,
          detectTransfers: AppSp.detectTransfers,
          detectRefunds: AppSp.detectRefunds,
        );

        final persisted = await _persistOutcome(
          db,
          outcome,
          rawSms: msg,
          smsHash: smsHash,
          bodyFingerprint: bodyFingerprint,
        );
        if (persisted.savedTx != null) {
          await _advanceWatermark(msg.receivedAt);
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

        final rawSms = RawSmsMessage(
          id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
          sender: sender.trim().isEmpty ? 'AD-HDFCBK' : sender.trim(),
          body: body.trim(),
          receivedAt: DateTime.now(),
        );
        final outcome = SmsParserEngine.parse(
          sms: rawSms,
          enabledSenders: senders,
          categories: categories,
          merchantRules: merchantRules,
          detectTransfers: AppSp.detectTransfers,
          detectRefunds: AppSp.detectRefunds,
        );

        if (saveIfValid && outcome.transaction != null) {
          final smsHash = SmsParserEngine.computeSmsHash(
            rawSms.sender,
            rawSms.body,
            rawSms.receivedAt,
          );
          final bodyFingerprint = SmsParserEngine.computeBodyFingerprint(
            rawSms.sender,
            rawSms.body,
          );
          await _persistOutcome(
            db,
            outcome,
            rawSms: rawSms,
            smsHash: smsHash,
            bodyFingerprint: bodyFingerprint,
          );
        }
        return outcome;
      } catch (e) {
        throw LocalException('Unable to parse custom SMS', cause: e);
      }
    });
  }
}

class _TxMatch {
  final String id;
  final String? smsId;
  final String? smsHash;
  final String? originalSms;
  final String? smsSender;
  final String? referenceNumber;
  final bool isLink;

  const _TxMatch({
    required this.id,
    this.smsId,
    this.smsHash,
    this.originalSms,
    this.smsSender,
    this.referenceNumber,
    required this.isLink,
  });
}
