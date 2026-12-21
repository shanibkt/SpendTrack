# Implementation Plan - Enhanced Backup and Restore Feature

This plan outlines the enhancements for the Backup and Restore feature in PaisaFlow, enabling seamless file picking, sharing via external apps (Google Drive, Email, WhatsApp, etc.), automated backup scheduling preferences, and enhanced validation.

## User Review Required

> [!IMPORTANT]
> **New Dependencies**: We will add `file_picker` and `share_plus` packages to `pubspec.yaml` to enable native file selection for restoring backups and sharing backup/CSV files.

## Open Questions

- Should automated backups be enabled by default or optional? (Proposed: Optional toggle in settings with Daily/Weekly/Monthly frequency).
- Should backup files be optionally encrypted with a password? (Proposed: JSON structure with schema version validation; encryption can be added as a future enhancement if requested).

## Proposed Changes

### Dependencies & Configuration
#### [MODIFY] [pubspec.yaml](file:///C:/Users/shani/Desktop/Projects/paisa_flow/pubspec.yaml)
- Add `file_picker: ^8.1.4` (or latest compatible)
- Add `share_plus: ^10.1.4` (or latest compatible)

### Service Layer
#### [MODIFY] [backup_local_service.dart](file:///C:/Users/shani/Desktop/Projects/paisa_flow/service/local_service/settings/backup_local_service.dart)
- Add `shareBackupFile(String filePath)` method using `share_plus`.
- Add `pickAndRestoreBackup()` method using `file_picker` to select `.json` files.
- Add support for auto-backup frequency saving in `AppSp` and check during app startup or data changes.

### BLoC Layer
#### [MODIFY] [settings_bloc.dart](file:///C:/Users/shani/Desktop/Projects/paisa_flow/ui/pages/settings/bloc/settings_bloc.dart)
- Add events: `ShareBackup`, `PickAndRestoreBackup`, `ChangeAutoBackupFrequency`.
- Handle successful actions and emit appropriate state updates.

### UI Layer
#### [MODIFY] [settings_sheets.dart](file:///C:/Users/shani/Desktop/Projects/paisa_flow/ui/pages/settings/widgets/settings_sheets.dart)
- Update `BackupManagerSheet`:
  - Add "Browse File & Restore" button using `file_picker`.
  - Add "Share" action button for each saved backup item in the list and CSV exports.
  - Add auto-backup scheduling toggle/picker.

## Verification Plan

### Automated Tests
- Run `flutter test` to ensure existing tests pass.

### Manual Verification
- Test creating a local backup.
- Test sharing a backup file via `share_plus`.
- Test picking and restoring a backup JSON file using `file_picker`.
- Test exporting and sharing CSV transactions.
