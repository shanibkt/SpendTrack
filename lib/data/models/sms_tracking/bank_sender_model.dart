import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

import '../../../util/app_db_constants.dart';

class BankSenderModel extends Equatable {
  final String? id;
  final String senderCode;
  final String bankName;
  final bool isEnabled;
  final DateTime createdAt;

  const BankSenderModel({
    this.id,
    required this.senderCode,
    required this.bankName,
    this.isEnabled = true,
    required this.createdAt,
  });

  factory BankSenderModel.fromMap(Map<String, Object?> map) => BankSenderModel(
    id: map[AppDbConstants.colId] as String?,
    senderCode: map[AppDbConstants.colSenderCode] as String,
    bankName: map[AppDbConstants.colBankName] as String,
    isEnabled: (map[AppDbConstants.colIsEnabled] as int? ?? 1) == 1,
    createdAt: DateTime.parse(map[AppDbConstants.colCreatedAt] as String),
  );

  Map<String, Object?> toMap() => {
    AppDbConstants.colId: id ?? const Uuid().v4(),
    AppDbConstants.colSenderCode: senderCode,
    AppDbConstants.colBankName: bankName,
    AppDbConstants.colIsEnabled: isEnabled ? 1 : 0,
    AppDbConstants.colCreatedAt: createdAt.toIso8601String(),
  };

  BankSenderModel copyWith({
    String? id,
    String? senderCode,
    String? bankName,
    bool? isEnabled,
    DateTime? createdAt,
  }) {
    return BankSenderModel(
      id: id ?? this.id,
      senderCode: senderCode ?? this.senderCode,
      bankName: bankName ?? this.bankName,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [id, senderCode, bankName, isEnabled, createdAt];
}
