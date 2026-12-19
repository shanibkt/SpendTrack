import 'package:equatable/equatable.dart';

class BackupFileItem extends Equatable {
  final String fileName;
  final String filePath;
  final DateTime createdAt;
  final int sizeBytes;

  const BackupFileItem({
    required this.fileName,
    required this.filePath,
    required this.createdAt,
    required this.sizeBytes,
  });

  @override
  List<Object?> get props => [fileName, filePath, createdAt, sizeBytes];
}

class SettingsDataModel extends Equatable {
  final String userName;
  final String themeModeKey;
  final String currencyFormat;
  final bool autoTrackingEnabled;
  final bool hasSmsPermission;
  final String scanFrequency;
  final bool detectTransfers;
  final bool detectRefunds;
  final bool budgetAlertsEnabled;
  final bool showBalanceCard;
  final int totalTransactions;
  final int totalCategories;
  final int totalBudgets;
  final List<BackupFileItem> backups;

  const SettingsDataModel({
    required this.userName,
    required this.themeModeKey,
    required this.currencyFormat,
    required this.autoTrackingEnabled,
    required this.hasSmsPermission,
    required this.scanFrequency,
    required this.detectTransfers,
    required this.detectRefunds,
    required this.budgetAlertsEnabled,
    required this.showBalanceCard,
    required this.totalTransactions,
    required this.totalCategories,
    required this.totalBudgets,
    required this.backups,
  });

  @override
  List<Object?> get props => [
    userName,
    themeModeKey,
    currencyFormat,
    autoTrackingEnabled,
    hasSmsPermission,
    scanFrequency,
    detectTransfers,
    detectRefunds,
    budgetAlertsEnabled,
    showBalanceCard,
    totalTransactions,
    totalCategories,
    totalBudgets,
    backups,
  ];
}
