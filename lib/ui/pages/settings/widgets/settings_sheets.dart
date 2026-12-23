import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/settings/settings_state_model.dart';
import '../../../../service/local_service/settings/backup_local_service.dart';
import '../../../../util/app_color.dart';
import '../../../../util/app_constants.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';
import '../../../widgets/offline_privacy_badge.dart';

class ThemePickerSheet extends StatelessWidget {
  final String currentTheme;

  const ThemePickerSheet({super.key, required this.currentTheme});

  @override
  Widget build(BuildContext context) {
    const options = [
      ('system', 'System Default', Icons.brightness_auto_rounded),
      ('light', 'Light Theme', Icons.light_mode_rounded),
      ('dark', 'Dark Theme', Icons.dark_mode_rounded),
    ];

    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: AppColor.divider(context),
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
          ),
          SizedBox(height: 16.h),
          appTextView(
            'App Appearance',
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
            color: AppColor.primaryText(context),
          ),
          SizedBox(height: 14.h),
          ...options.map((opt) {
            final isSel = opt.$1 == currentTheme;
            return Padding(
              padding: EdgeInsets.only(bottom: 10.h),
              child: appButton(
                onPressed: () => Navigator.of(context).pop(opt.$1),
                variant: AppButtonVariant.container,
                borderColor: isSel
                    ? AppColor.electricEmerald
                    : AppColor.divider(context),
                backgroundColor: isSel
                    ? AppColor.mintTint(context)
                    : AppColor.background(context),
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
                child: Row(
                  children: [
                    Icon(
                      opt.$3,
                      size: 20.sp,
                      color: isSel
                          ? AppColor.electricEmerald
                          : AppColor.secondaryText(context),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: appTextView(
                        opt.$2,
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                        color: AppColor.primaryText(context),
                      ),
                    ),
                    if (isSel)
                      Icon(
                        Icons.check_circle_rounded,
                        size: 20.sp,
                        color: AppColor.electricEmerald,
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class BackupManagerSheet extends StatefulWidget {
  final List<BackupFileItem> backups;
  final VoidCallback onCreateBackup;
  final VoidCallback onExportCsv;
  final void Function(String filePath, ImportMode mode) onRestoreFile;
  final void Function(String jsonOrCsv, ImportMode mode) onImportJson;
  final void Function(ImportMode mode) onPickAndRestore;
  final ValueChanged<String> onShareFile;

  const BackupManagerSheet({
    super.key,
    required this.backups,
    required this.onCreateBackup,
    required this.onExportCsv,
    required this.onRestoreFile,
    required this.onImportJson,
    required this.onPickAndRestore,
    required this.onShareFile,
  });

  @override
  State<BackupManagerSheet> createState() => _BackupManagerSheetState();
}

class _BackupManagerSheetState extends State<BackupManagerSheet> {
  final TextEditingController _jsonCtrl = TextEditingController();
  bool _showJsonImport = false;
  ImportMode _importMode = ImportMode.merge;

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h + bottomInset),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: AppColor.divider(context),
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
            ),
            SizedBox(height: 16.h),
            appTextView(
              'Local Backup & Export',
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 4.h),
            appTextView(
              'Restore from a SpendTrack JSON snapshot or Budgetify/SpendTrack CSV file (Month, Date, Time, Type, Amount, Category, Merchant, Account, Bank, Notes).',
              fontSize: 12.sp,
              color: AppColor.secondaryText(context),
            ),
            SizedBox(height: 14.h),
            Row(
              children: [
                Expanded(
                  child: appButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onCreateBackup();
                    },
                    label: 'Create Backup',
                    icon: Icons.backup_outlined,
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: appButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onExportCsv();
                    },
                    label: 'Export CSV',
                    icon: Icons.table_chart_outlined,
                    variant: AppButtonVariant.secondary,
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),
            appTextView(
              'Import Mode',
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 6.h),
            Row(
              children: [
                Expanded(
                  child: appButton(
                    onPressed: () =>
                        setState(() => _importMode = ImportMode.merge),
                    label: 'Merge (Safe)',
                    variant: _importMode == ImportMode.merge
                        ? AppButtonVariant.primary
                        : AppButtonVariant.outlined,
                    height: 36.h,
                    fontSize: 12.sp,
                  ),
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: appButton(
                    onPressed: () =>
                        setState(() => _importMode = ImportMode.replace),
                    label: 'Replace All',
                    variant: _importMode == ImportMode.replace
                        ? AppButtonVariant.primary
                        : AppButtonVariant.outlined,
                    backgroundColor: _importMode == ImportMode.replace
                        ? AppColor.warningAmber
                        : null,
                    foregroundColor: _importMode == ImportMode.replace
                        ? AppColor.midnightNavy
                        : null,
                    height: 36.h,
                    fontSize: 12.sp,
                  ),
                ),
              ],
            ),
            SizedBox(height: 4.h),
            appTextView(
              _importMode == ImportMode.merge
                  ? 'Skips duplicates and keeps existing transactions and read SMS history.'
                  : 'Replaces current transactions while preserving read SMS history.',
              fontSize: 11.sp,
              color: AppColor.secondaryText(context),
            ),
            SizedBox(height: 12.h),
            Row(
              children: [
                Expanded(
                  child: appButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onPickAndRestore(_importMode);
                    },
                    label: 'Import JSON/CSV',
                    icon: Icons.folder_open_rounded,
                    variant: AppButtonVariant.outlined,
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: appButton(
                    onPressed: () =>
                        setState(() => _showJsonImport = !_showJsonImport),
                    label: _showJsonImport ? 'Hide Paste' : 'Paste JSON/CSV',
                    icon: Icons.code_rounded,
                    variant: AppButtonVariant.outlined,
                  ),
                ),
              ],
            ),
            if (_showJsonImport) ...[
              SizedBox(height: 12.h),
              TextField(
                controller: _jsonCtrl,
                maxLines: 4,
                style: TextStyle(
                  fontSize: 12.sp,
                  color: AppColor.primaryText(context),
                ),
                decoration: InputDecoration(
                  hintText: 'Paste SpendTrack JSON or CSV data...',
                  filled: true,
                  fillColor: AppColor.background(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                ),
              ),
              SizedBox(height: 8.h),
              appButton(
                onPressed: () {
                  final pasted = _jsonCtrl.text;
                  final mode = _importMode;
                  Navigator.of(context).pop();
                  widget.onImportJson(pasted, mode);
                },
                label: _importMode == ImportMode.merge
                    ? 'Merge Pasted Data'
                    : 'Replace With Pasted Data',
                width: double.infinity,
              ),
            ],
            SizedBox(height: 16.h),
            appTextView(
              'Saved Local Backups (${widget.backups.length})',
              fontSize: 13.5.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 8.h),
            if (widget.backups.isEmpty)
              appTextView(
                'No local backup snapshots created yet.',
                fontSize: 12.sp,
                color: AppColor.secondaryText(context),
              )
            else
              ...widget.backups.take(5).map((b) {
                final kb = (b.sizeBytes / 1024).toStringAsFixed(1);
                return Padding(
                  padding: EdgeInsets.only(bottom: 8.h),
                  child: Container(
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: AppColor.background(context),
                      borderRadius: BorderRadius.circular(14.r),
                      border: Border.all(color: AppColor.divider(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 18.sp,
                          color: AppColor.premiumBlue,
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              appTextView(
                                b.fileName,
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w600,
                                color: AppColor.primaryText(context),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              appTextView(
                                '${CommonMethods.formatDateTime(b.createdAt)} • $kb KB',
                                fontSize: 10.5.sp,
                                color: AppColor.secondaryText(context),
                              ),
                            ],
                          ),
                        ),
                        appButton(
                          onPressed: () => widget.onShareFile(b.filePath),
                          variant: AppButtonVariant.ghost,
                          width: 32.w,
                          height: 32.w,
                          padding: EdgeInsets.zero,
                          borderRadius: 10.r,
                          tooltip: 'Share Backup',
                          child: Icon(
                            Icons.share_outlined,
                            size: 18.sp,
                            color: AppColor.secondaryText(context),
                          ),
                        ),
                        SizedBox(width: 6.w),
                        appButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onRestoreFile(b.filePath, _importMode);
                          },
                          label: _importMode == ImportMode.merge
                              ? 'Merge'
                              : 'Replace',
                          variant: AppButtonVariant.secondary,
                          height: 32.h,
                          padding: EdgeInsets.symmetric(horizontal: 10.w),
                          fontSize: 11.5.sp,
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class PrivacyInfoSheet extends StatelessWidget {
  const PrivacyInfoSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 28.h),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: AppColor.divider(context),
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
          ),
          SizedBox(height: 16.h),
          appTextView(
            'Privacy & Local Storage Architecture',
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
            color: AppColor.primaryText(context),
          ),
          SizedBox(height: 10.h),
          const OfflinePrivacyBadge(),
          SizedBox(height: 14.h),
          appTextView(
            '• Zero Internet Access: SpendTrack omits Android INTERNET permissions and contains zero telemetry, analytics SDKs, or cloud APIs.\n'
            '• On-Device SMS Engine: Bank messages are parsed locally via deterministic pattern matching.\n'
            '• Sandbox Storage: Your SQLite database lives inside private application storage isolated by Android OS sandboxing.\n'
            '• Full Ownership: Export CSV/JSON backups or wipe all local records anytime.',
            fontSize: 13.sp,
            color: AppColor.secondaryText(context),
            height: 1.55,
          ),
          SizedBox(height: 18.h),
          appButton(
            onPressed: () => Navigator.of(context).pop(),
            label: 'Got It',
            width: double.infinity,
          ),
        ],
      ),
    );
  }
}

class AboutInfoSheet extends StatelessWidget {
  final String? appVersion;

  const AboutInfoSheet({super.key, this.appVersion});

  @override
  Widget build(BuildContext context) {
    final resolvedVersion = appVersion ?? AppConstants.appVersion;
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 28.h),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: AppColor.divider(context),
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
          ),
          SizedBox(height: 16.h),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12.r),
                child: Image.asset(
                  AppConstants.appLogoPath,
                  width: 40.w,
                  height: 40.w,
                  fit: BoxFit.cover,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: appTextView(
                  'SpendTrack $resolvedVersion',
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColor.primaryText(context),
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          appTextView(
            'Privacy-first offline personal expense tracker powered by local SQLite & BLoC.',
            fontSize: 13.sp,
            color: AppColor.secondaryText(context),
            height: 1.45,
          ),
          SizedBox(height: 14.h),
          appTextView(
            'Open-Source Packages Used:\n'
            '• flutter_bloc, bloc_concurrency, equatable (MIT)\n'
            '• sqflite, path, path_provider (BSD-3-Clause / MIT)\n'
            '• shared_preferences, flutter_screenutil, intl (BSD / Apache)',
            fontSize: 12.sp,
            color: AppColor.secondaryText(context),
            height: 1.5,
          ),
          SizedBox(height: 18.h),
          appButton(
            onPressed: () {
              Navigator.of(context).pop();
              showLicensePage(
                context: context,
                applicationName: AppConstants.appName,
                applicationVersion: resolvedVersion,
              );
            },
            label: 'View Full License Registry',
            variant: AppButtonVariant.secondary,
            width: double.infinity,
          ),
        ],
      ),
    );
  }
}
