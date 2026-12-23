import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

import '../../../util/app_db_constants.dart';
import '../../../util/money_math.dart';
import '../transaction/transaction_model.dart';
import 'bank_sender_model.dart';

class SmsLogModel extends Equatable {
  final String? id;
  final String senderId;
  final String body;
  final DateTime receivedAt;
  final String status; // parsed | ignored | unrecognized | duplicate
  final double? parsedAmount;
  final String? parsedMerchant;
  final String? failureReason;
  final DateTime createdAt;

  const SmsLogModel({
    this.id,
    required this.senderId,
    required this.body,
    required this.receivedAt,
    required this.status,
    this.parsedAmount,
    this.parsedMerchant,
    this.failureReason,
    required this.createdAt,
  });

  factory SmsLogModel.fromMap(Map<String, Object?> map) => SmsLogModel(
    id: map[AppDbConstants.colId]?.toString(),
    senderId: (map[AppDbConstants.colSenderId] as String?) ?? '',
    body: (map[AppDbConstants.colBody] as String?) ?? '',
    receivedAt:
        DateTime.tryParse(map[AppDbConstants.colReceivedAt]?.toString() ?? '') ??
        DateTime.now(),
    status: (map[AppDbConstants.colStatus] as String?) ?? '',
    parsedAmount: map[AppDbConstants.colParsedAmount] != null
        ? MoneyMath.fromDbPaise(map[AppDbConstants.colParsedAmount])
        : null,
    parsedMerchant: map[AppDbConstants.colParsedMerchant] as String?,
    failureReason: map[AppDbConstants.colFailureReason] as String?,
    createdAt:
        DateTime.tryParse(map[AppDbConstants.colCreatedAt]?.toString() ?? '') ??
        DateTime.now(),
  );

  Map<String, Object?> toMap() => {
    AppDbConstants.colId: id ?? const Uuid().v4(),
    AppDbConstants.colSenderId: senderId,
    AppDbConstants.colBody: body,
    AppDbConstants.colReceivedAt: receivedAt.toIso8601String(),
    AppDbConstants.colStatus: status,
    AppDbConstants.colParsedAmount: parsedAmount != null ? MoneyMath.toPaise(parsedAmount!) : null,
    AppDbConstants.colParsedMerchant: parsedMerchant,
    AppDbConstants.colFailureReason: failureReason,
    AppDbConstants.colCreatedAt: createdAt.toIso8601String(),
  };

  @override
  List<Object?> get props => [
    id,
    senderId,
    body,
    receivedAt,
    status,
    parsedAmount,
    parsedMerchant,
    failureReason,
    createdAt,
  ];
}

class SmsTrackingOverview extends Equatable {
  final bool autoTrackingEnabled;
  final bool hasSmsPermission;
  final bool hasNotificationPermission;
  final DateTime? lastScanAt;
  final int totalAnalyzed;
  final int validTransactions;
  final int ignoredMessages;
  final int unrecognizedMessages;
  final int duplicateMessages;
  final bool detectTransfers;
  final bool detectRefunds;
  final List<BankSenderModel> senders;
  final List<SmsLogModel> unrecognizedLogs;

  const SmsTrackingOverview({
    required this.autoTrackingEnabled,
    required this.hasSmsPermission,
    this.hasNotificationPermission = true,
    this.lastScanAt,
    required this.totalAnalyzed,
    required this.validTransactions,
    required this.ignoredMessages,
    required this.unrecognizedMessages,
    required this.duplicateMessages,
    required this.detectTransfers,
    required this.detectRefunds,
    required this.senders,
    required this.unrecognizedLogs,
  });

  @override
  List<Object?> get props => [
    autoTrackingEnabled,
    hasSmsPermission,
    hasNotificationPermission,
    lastScanAt,
    totalAnalyzed,
    validTransactions,
    ignoredMessages,
    unrecognizedMessages,
    duplicateMessages,
    detectTransfers,
    detectRefunds,
    senders,
    unrecognizedLogs,
  ];
}

class SmsScanResult extends Equatable {
  final int analyzedCount;
  final int detectedCount;
  final int ignoredCount;
  final int unrecognizedCount;
  final int duplicateCount;
  final int skippedAlreadyReadCount;
  final int linkedCount;
  final List<TransactionModel> newlyAddedTransactions;

  const SmsScanResult({
    required this.analyzedCount,
    required this.detectedCount,
    required this.ignoredCount,
    required this.unrecognizedCount,
    required this.duplicateCount,
    this.skippedAlreadyReadCount = 0,
    this.linkedCount = 0,
    required this.newlyAddedTransactions,
  });

  @override
  List<Object?> get props => [
    analyzedCount,
    detectedCount,
    ignoredCount,
    unrecognizedCount,
    duplicateCount,
    skippedAlreadyReadCount,
    linkedCount,
    newlyAddedTransactions,
  ];
}
