part of 'settings_bloc.dart';

abstract class SettingsEvent extends Equatable {
  const SettingsEvent();

  @override
  List<Object?> get props => [];
}

class FetchSettings extends SettingsEvent {
  const FetchSettings();
}

class ChangeThemeMode extends SettingsEvent {
  final String themeModeKey; // light | dark | system

  const ChangeThemeMode(this.themeModeKey);

  @override
  List<Object?> get props => [themeModeKey];
}

class ChangeCurrencyFormat extends SettingsEvent {
  final String format; // indian | intl

  const ChangeCurrencyFormat(this.format);

  @override
  List<Object?> get props => [format];
}

class ChangeScanFrequency extends SettingsEvent {
  final String frequency;

  const ChangeScanFrequency(this.frequency);

  @override
  List<Object?> get props => [frequency];
}

class UpdateUserProfileName extends SettingsEvent {
  final String name;

  const UpdateUserProfileName(this.name);

  @override
  List<Object?> get props => [name];
}

class ToggleShowBalanceCard extends SettingsEvent {
  final bool show;

  const ToggleShowBalanceCard(this.show);

  @override
  List<Object?> get props => [show];
}

class ToggleBudgetAlerts extends SettingsEvent {
  final bool enabled;

  const ToggleBudgetAlerts(this.enabled);

  @override
  List<Object?> get props => [enabled];
}

class CreateLocalBackup extends SettingsEvent {
  const CreateLocalBackup();
}

class ExportTransactionsCsv extends SettingsEvent {
  const ExportTransactionsCsv();
}

class RestoreLocalBackup extends SettingsEvent {
  final String filePath;
  final ImportMode mode;

  const RestoreLocalBackup(this.filePath, {this.mode = ImportMode.merge});

  @override
  List<Object?> get props => [filePath, mode];
}

class RestoreBackupFromJson extends SettingsEvent {
  final String jsonContent;
  final ImportMode mode;

  const RestoreBackupFromJson(this.jsonContent, {this.mode = ImportMode.merge});

  @override
  List<Object?> get props => [jsonContent, mode];
}

class RestoreBackupFromCsv extends SettingsEvent {
  final String csvContent;
  final ImportMode mode;

  const RestoreBackupFromCsv(this.csvContent, {this.mode = ImportMode.merge});

  @override
  List<Object?> get props => [csvContent, mode];
}

class ShareBackupFile extends SettingsEvent {
  final String filePath;

  const ShareBackupFile(this.filePath);

  @override
  List<Object?> get props => [filePath];
}

class PickAndRestoreBackup extends SettingsEvent {
  final ImportMode mode;

  const PickAndRestoreBackup({this.mode = ImportMode.merge});

  @override
  List<Object?> get props => [mode];
}

class DeleteAllAppData extends SettingsEvent {
  final bool reseedSampleData;

  const DeleteAllAppData({this.reseedSampleData = false});

  @override
  List<Object?> get props => [reseedSampleData];
}
