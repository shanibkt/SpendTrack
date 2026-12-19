import 'package:equatable/equatable.dart';

import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';

class TransactionModel extends Equatable {
  final int? id;
  final double amount;
  final String type; // expense | income | transfer | refund
  final int? categoryId;
  final String categoryName;
  final String merchant;
  final String? description;
  final DateTime transactionDate;
  final String? accountMask;
  final String? bankName;
  final String paymentMethod;
  final String? referenceNumber;
  final String detectionSource; // sms | manual
  final String? originalSms;
  final String? smsSender;
  final String? smsHash;
  final String? notes;
  final bool isReported;
  final DateTime createdAt;
  final DateTime updatedAt;

  const TransactionModel({
    this.id,
    required this.amount,
    required this.type,
    this.categoryId,
    required this.categoryName,
    required this.merchant,
    this.description,
    required this.transactionDate,
    this.accountMask,
    this.bankName,
    this.paymentMethod = 'UPI',
    this.referenceNumber,
    this.detectionSource = AppConstants.sourceManual,
    this.originalSms,
    this.smsSender,
    this.smsHash,
    this.notes,
    this.isReported = false,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isAutoDetected => detectionSource == AppConstants.sourceSms;
  bool get isExpense => type == AppConstants.typeExpense;
  bool get isIncome =>
      type == AppConstants.typeIncome || type == AppConstants.typeRefund;

  factory TransactionModel.fromMap(Map<String, Object?> map) =>
      TransactionModel(
        id: map[AppDbConstants.colId] as int?,
        amount: (map[AppDbConstants.colAmount] as num).toDouble(),
        type: map[AppDbConstants.colType] as String,
        categoryId: map[AppDbConstants.colCategoryId] as int?,
        categoryName: map[AppDbConstants.colCategoryName] as String,
        merchant: map[AppDbConstants.colMerchant] as String,
        description: map[AppDbConstants.colDescription] as String?,
        transactionDate: DateTime.parse(
          map[AppDbConstants.colTransactionDate] as String,
        ),
        accountMask: map[AppDbConstants.colAccountMask] as String?,
        bankName: map[AppDbConstants.colBankName] as String?,
        paymentMethod: map[AppDbConstants.colPaymentMethod] as String? ?? 'UPI',
        referenceNumber: map[AppDbConstants.colReferenceNumber] as String?,
        detectionSource:
            map[AppDbConstants.colDetectionSource] as String? ??
            AppConstants.sourceManual,
        originalSms: map[AppDbConstants.colOriginalSms] as String?,
        smsSender: map[AppDbConstants.colSmsSender] as String?,
        smsHash: map[AppDbConstants.colSmsHash] as String?,
        notes: map[AppDbConstants.colNotes] as String?,
        isReported: (map[AppDbConstants.colIsReported] as int? ?? 0) == 1,
        createdAt: DateTime.parse(map[AppDbConstants.colCreatedAt] as String),
        updatedAt: DateTime.parse(map[AppDbConstants.colUpdatedAt] as String),
      );

  Map<String, Object?> toMap() => {
    if (id != null) AppDbConstants.colId: id,
    AppDbConstants.colAmount: amount,
    AppDbConstants.colType: type,
    AppDbConstants.colCategoryId: categoryId,
    AppDbConstants.colCategoryName: categoryName,
    AppDbConstants.colMerchant: merchant,
    AppDbConstants.colDescription: description,
    AppDbConstants.colTransactionDate: transactionDate.toIso8601String(),
    AppDbConstants.colAccountMask: accountMask,
    AppDbConstants.colBankName: bankName,
    AppDbConstants.colPaymentMethod: paymentMethod,
    AppDbConstants.colReferenceNumber: referenceNumber,
    AppDbConstants.colDetectionSource: detectionSource,
    AppDbConstants.colOriginalSms: originalSms,
    AppDbConstants.colSmsSender: smsSender,
    AppDbConstants.colSmsHash: smsHash,
    AppDbConstants.colNotes: notes,
    AppDbConstants.colIsReported: isReported ? 1 : 0,
    AppDbConstants.colCreatedAt: createdAt.toIso8601String(),
    AppDbConstants.colUpdatedAt: updatedAt.toIso8601String(),
  };

  TransactionModel copyWith({
    int? id,
    double? amount,
    String? type,
    int? categoryId,
    String? categoryName,
    String? merchant,
    String? description,
    DateTime? transactionDate,
    String? accountMask,
    String? bankName,
    String? paymentMethod,
    String? referenceNumber,
    String? detectionSource,
    String? originalSms,
    String? smsSender,
    String? smsHash,
    String? notes,
    bool? isReported,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      merchant: merchant ?? this.merchant,
      description: description ?? this.description,
      transactionDate: transactionDate ?? this.transactionDate,
      accountMask: accountMask ?? this.accountMask,
      bankName: bankName ?? this.bankName,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      detectionSource: detectionSource ?? this.detectionSource,
      originalSms: originalSms ?? this.originalSms,
      smsSender: smsSender ?? this.smsSender,
      smsHash: smsHash ?? this.smsHash,
      notes: notes ?? this.notes,
      isReported: isReported ?? this.isReported,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    amount,
    type,
    categoryId,
    categoryName,
    merchant,
    description,
    transactionDate,
    accountMask,
    bankName,
    paymentMethod,
    referenceNumber,
    detectionSource,
    originalSms,
    smsSender,
    smsHash,
    notes,
    isReported,
    createdAt,
    updatedAt,
  ];
}

class TransactionFilter extends Equatable {
  final String search;
  final String type; // all | expense | income | transfer | refund
  final String categoryName; // All or specific
  final String accountMask; // All or specific
  final String detectionSource; // all | sms | manual
  final DateTime? startDate;
  final DateTime? endDate;

  const TransactionFilter({
    this.search = '',
    this.type = 'all',
    this.categoryName = 'All',
    this.accountMask = 'All',
    this.detectionSource = 'all',
    this.startDate,
    this.endDate,
  });

  bool get hasAdvancedFilters =>
      categoryName != 'All' ||
      accountMask != 'All' ||
      detectionSource != 'all' ||
      startDate != null ||
      endDate != null;

  TransactionFilter copyWith({
    String? search,
    String? type,
    String? categoryName,
    String? accountMask,
    String? detectionSource,
    DateTime? startDate,
    DateTime? endDate,
    bool clearDateRange = false,
  }) {
    return TransactionFilter(
      search: search ?? this.search,
      type: type ?? this.type,
      categoryName: categoryName ?? this.categoryName,
      accountMask: accountMask ?? this.accountMask,
      detectionSource: detectionSource ?? this.detectionSource,
      startDate: clearDateRange ? null : (startDate ?? this.startDate),
      endDate: clearDateRange ? null : (endDate ?? this.endDate),
    );
  }

  @override
  List<Object?> get props => [
    search,
    type,
    categoryName,
    accountMask,
    detectionSource,
    startDate,
    endDate,
  ];
}

class TransactionListBundle extends Equatable {
  final List<TransactionModel> transactions;
  final double totalIncome;
  final double totalExpense;
  final List<String> availableAccounts;
  final bool hasMore;

  const TransactionListBundle({
    required this.transactions,
    required this.totalIncome,
    required this.totalExpense,
    required this.availableAccounts,
    this.hasMore = false,
  });

  @override
  List<Object?> get props => [
    transactions,
    totalIncome,
    totalExpense,
    availableAccounts,
    hasMore,
  ];
}
