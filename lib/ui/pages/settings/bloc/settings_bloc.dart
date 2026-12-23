import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/settings/settings_state_model.dart';
import '../../../../service/local_service/app_database.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../service/local_service/settings/backup_local_service.dart';
import '../../../../util/app_sp.dart';

part 'settings_event.dart';
part 'settings_state.dart';

class SettingsBloc extends Bloc<SettingsEvent, SettingsState> {
  final BackupLocalService _backupService;

  SettingsBloc({BackupLocalService? backupService})
    : _backupService = backupService ?? BackupLocalService(),
      super(SettingsInitial()) {
    on<FetchSettings>((event, emit) async {
      emit(SettingsLoading());
      try {
        final data = await _backupService.fetchSettingsData();
        emit(SettingsLoaded(data));
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('Unable to load settings'));
      }
    });

    on<ChangeThemeMode>((event, emit) async {
      await AppSp.setThemeModeKey(event.themeModeKey);
      emit(
        SettingsThemeUpdated(
          themeModeKey: event.themeModeKey,
          message: 'Theme updated',
        ),
      );
    });

    on<ChangeCurrencyFormat>((event, emit) async {
      await AppSp.setCurrencyFormat(event.format);
      emit(const SettingsActionSuccess('Currency format updated'));
    });

    on<ChangeScanFrequency>((event, emit) async {
      await AppSp.setScanFrequency(event.frequency);
      emit(const SettingsActionSuccess('SMS scan schedule updated'));
    });

    on<UpdateUserProfileName>((event, emit) async {
      if (event.name.trim().isEmpty) {
        emit(const SettingsError('Display name cannot be empty'));
        return;
      }
      await AppSp.setUserName(event.name.trim());
      emit(const SettingsActionSuccess('Display name updated'));
    });

    on<ToggleShowBalanceCard>((event, emit) async {
      await AppSp.setShowBalanceCard(event.show);
      emit(const SettingsActionSuccess('Dashboard preference saved'));
    });

    on<ToggleBudgetAlerts>((event, emit) async {
      await AppSp.setBudgetAlertsEnabled(event.enabled);
      emit(const SettingsActionSuccess('Budget alert preference saved'));
    });

    on<CreateLocalBackup>((event, emit) async {
      try {
        final item = await _backupService.createBackup();
        await _backupService.shareBackupFile(item.filePath);
        emit(
          SettingsActionSuccess('Database backup completed: ${item.fileName}'),
        );
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('Backup failed'));
      }
    });

    on<ExportTransactionsCsv>((event, emit) async {
      try {
        final filePath = await _backupService.exportTransactionsCsv();
        await _backupService.shareBackupFile(filePath);
        emit(SettingsActionSuccess('CSV exported successfully'));
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('Export failed'));
      }
    });

    String formatImportMessage(BackupImportResult result, {String? suffix}) {
      if (result.mode == ImportMode.replace) {
        return 'Restored ${result.importedCount} transactions${suffix ?? ''}';
      }
      if (result.importedCount == 0 && result.skippedCount > 0) {
        return 'All ${result.skippedCount} transactions already exist — nothing duplicated';
      }
      if (result.skippedCount > 0) {
        return 'Merged ${result.importedCount} new (${result.skippedCount} duplicates skipped)';
      }
      return 'Merged ${result.importedCount} transactions${suffix ?? ''}';
    }

    on<RestoreLocalBackup>((event, emit) async {
      try {
        final result = await _backupService.restoreBackupFromFileWithResult(
          event.filePath,
          mode: event.mode,
        );
        emit(
          SettingsActionSuccess(
            formatImportMessage(result, suffix: ' from backup'),
          ),
        );
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('Backup restoration failed'));
      }
    });

    on<RestoreBackupFromJson>((event, emit) async {
      try {
        final result = await _backupService.restoreBackupFromContentWithResult(
          event.jsonContent,
          mode: event.mode,
        );
        emit(SettingsActionSuccess(formatImportMessage(result)));
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('Backup restoration failed'));
      }
    });

    on<RestoreBackupFromCsv>((event, emit) async {
      try {
        final result = await _backupService.restoreBackupFromCsvWithResult(
          event.csvContent,
          mode: event.mode,
        );
        emit(
          SettingsActionSuccess(
            formatImportMessage(result, suffix: ' from CSV'),
          ),
        );
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('CSV restoration failed'));
      }
    });

    on<ShareBackupFile>((event, emit) async {
      try {
        await _backupService.shareBackupFile(event.filePath);
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('Failed to share backup file'));
      }
    });

    on<PickAndRestoreBackup>((event, emit) async {
      try {
        final result = await _backupService.pickAndRestoreBackupWithResult(
          mode: event.mode,
        );
        if (result != null &&
            (result.importedCount > 0 || result.skippedCount > 0)) {
          emit(
            SettingsActionSuccess(
              formatImportMessage(result, suffix: ' from picked backup'),
            ),
          );
        }
      } on LocalException catch (e) {
        emit(SettingsError(e.message));
      } catch (_) {
        emit(const SettingsError('Backup restoration failed'));
      }
    });

    on<DeleteAllAppData>((event, emit) async {
      try {
        await AppDatabase().resetAllUserData(
          reseedSampleData: event.reseedSampleData,
        );
        if (!event.reseedSampleData) {
          await AppSp.clearLastScanTime();
          await AppSp.clearSmsWatermarkTime();
          await AppSp.clearImportedCsvRange();
        }
        emit(
          SettingsActionSuccess(
            event.reseedSampleData
                ? 'Sample data restored cleanly'
                : 'All application data cleared from device',
          ),
        );
      } catch (_) {
        emit(const SettingsError('Unable to clear local database'));
      }
    });
  }
}
