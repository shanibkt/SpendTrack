import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

import '../../../util/app_constants.dart';
import '../../../util/app_db_constants.dart';
import '../../../util/money_math.dart';

class TransactionModel extends Equatable {
  final String? id;
  final double amount;
  final String type; // expense | income | transfer | refund
  final String? categoryId;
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
  final String? smsId;
  final String? smsHash;
  final String? notes;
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
    this.smsId,
    this.smsHash,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isAutoDetected => detectionSource == AppConstants.sourceSms;
  bool get isExpense => type == AppConstants.typeExpense;
  bool get isIncome =>
      type == AppConstants.typeIncome || type == AppConstants.typeRefund;

  factory TransactionModel.fromMap(Map<String, Object?> map) =>
      TransactionModel(
        id: map[AppDbConstants.colId]?.toString(),
        amount: MoneyMath.fromDbPaise(map[AppDbConstants.colAmount]),
        type: (map[AppDbConstants.colType] as String?) ?? AppConstants.typeExpense,
        categoryId: map[AppDbConstants.colCategoryId]?.toString(),
        categoryName:
            (map[AppDbConstants.colCategoryName] as String?) ?? 'Other',
        merchant: (map[AppDbConstants.colMerchant] as String?) ?? '',
        description: map[AppDbConstants.colDescription] as String?,
        transactionDate:
            (map[AppDbConstants.colTxDateMs] is num)
            ? DateTime.fromMillisecondsSinceEpoch(
                (map[AppDbConstants.colTxDateMs] as num).toInt(),
              )
            : (DateTime.tryParse(
                    map[AppDbConstants.colTransactionDate]?.toString() ?? '',
                  ) ??
                  DateTime.now()),
        accountMask: map[AppDbConstants.colAccountMask] as String?,
        bankName: map[AppDbConstants.colBankName] as String?,
        paymentMethod: map[AppDbConstants.colPaymentMethod] as String? ?? 'UPI',
        referenceNumber: map[AppDbConstants.colReferenceNumber] as String?,
        detectionSource:
            map[AppDbConstants.colDetectionSource] as String? ??
            AppConstants.sourceManual,
        originalSms: map[AppDbConstants.colOriginalSms] as String?,
        smsSender: map[AppDbConstants.colSmsSender] as String?,
        smsId: map[AppDbConstants.colSmsId] as String?,
        smsHash: map[AppDbConstants.colSmsHash] as String?,
        notes: map[AppDbConstants.colNotes] as String?,
        createdAt:
            DateTime.tryParse(
              map[AppDbConstants.colCreatedAt]?.toString() ?? '',
            ) ??
            DateTime.now(),
        updatedAt:
            DateTime.tryParse(
              map[AppDbConstants.colUpdatedAt]?.toString() ?? '',
            ) ??
            DateTime.now(),
      );

  Map<String, Object?> toMap() => {
    AppDbConstants.colId: id ?? const Uuid().v4(),
    AppDbConstants.colAmount: MoneyMath.toPaise(amount),
    AppDbConstants.colType: type,
    AppDbConstants.colCategoryId: categoryId,
    AppDbConstants.colCategoryName: categoryName,
    AppDbConstants.colMerchant: merchant,
    AppDbConstants.colDescription: description,
    AppDbConstants.colTransactionDate: transactionDate.toIso8601String(),
    AppDbConstants.colTxDateMs: transactionDate.millisecondsSinceEpoch,
    AppDbConstants.colAccountMask: accountMask,
    AppDbConstants.colBankName: bankName,
    AppDbConstants.colPaymentMethod: paymentMethod,
    AppDbConstants.colReferenceNumber: referenceNumber,
    AppDbConstants.colDetectionSource: detectionSource,
    AppDbConstants.colOriginalSms: originalSms,
    AppDbConstants.colSmsSender: smsSender,
    AppDbConstants.colSmsId: smsId,
    AppDbConstants.colSmsHash: smsHash,
    AppDbConstants.colNotes: notes,
    AppDbConstants.colCreatedAt: createdAt.toIso8601String(),
    AppDbConstants.colUpdatedAt: updatedAt.toIso8601String(),
  };

  TransactionModel copyWith({
    String? id,
    double? amount,
    String? type,
    String? categoryId,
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
    String? smsId,
    String? smsHash,
    String? notes,
    bool clearNotes = false,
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
      smsId: smsId ?? this.smsId,
      smsHash: smsHash ?? this.smsHash,
      notes: clearNotes ? null : (notes ?? this.notes),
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
    smsId,
    smsHash,
    notes,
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
  final String datePreset; // all | this_month | last_month | last_7_days | last_30_days | custom
  final DateTime? startDate;
  final DateTime? endDate;

  const TransactionFilter({
    this.search = '',
    this.type = 'all',
    this.categoryName = 'All',
    this.accountMask = 'All',
    this.detectionSource = 'all',
    this.datePreset = 'this_month',
    this.startDate,
    this.endDate,
  });

  static TransactionFilter thisMonth() => withPreset('this_month');

  static TransactionFilter withPreset(String preset, {TransactionFilter? base}) {
    final now = DateTime.now();
    DateTime? start;
    DateTime? end;

    switch (preset) {
      case 'this_month':
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
        break;
      case 'last_month':
        final prev = now.month == 1 ? DateTime(now.year - 1, 12, 1) : DateTime(now.year, now.month - 1, 1);
        start = DateTime(prev.year, prev.month, 1);
        end = DateTime(prev.year, prev.month + 1, 0, 23, 59, 59);
        break;
      case 'last_7_days':
        start = now.subtract(const Duration(days: 7));
        end = now;
        break;
      case 'last_30_days':
        start = now.subtract(const Duration(days: 30));
        end = now;
        break;
      case 'all':
        start = null;
        end = null;
        break;
      case 'custom':
        start = base?.startDate;
        end = base?.endDate;
        break;
    }

    return (base ?? const TransactionFilter()).copyWith(
      datePreset: preset,
      startDate: start,
      endDate: end,
    );
  }

  bool get hasAdvancedFilters =>
      categoryName != 'All' ||
      accountMask != 'All' ||
      detectionSource != 'all' ||
      datePreset != 'this_month' ||
      startDate != null ||
      endDate != null;

  TransactionFilter copyWith({
    String? search,
    String? type,
    String? categoryName,
    String? accountMask,
    String? detectionSource,
    String? datePreset,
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
      datePreset: datePreset ?? this.datePreset,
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
    datePreset,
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
