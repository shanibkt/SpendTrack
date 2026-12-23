import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/settings/settings_state_model.dart';
import '../../../service/local_service/settings/backup_local_service.dart';
import '../../../service/local_service/sms/android_sms_channel.dart';
import '../../../util/app_color.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_route.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/error_state_widget.dart';
import '../../widgets/loading_skeleton_widget.dart';
import '../../widgets/offline_privacy_badge.dart';
import '../categories/categories_page.dart';
import '../onboarding/onboarding_page.dart';
import '../sms_tracking/sms_tracking_page.dart';
import 'bloc/settings_bloc.dart';
import 'widgets/settings_sheets.dart';

class SettingsPage extends StatefulWidget {
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final VoidCallback? onDataMutated;

  const SettingsPage({
    super.key,
    required this.onThemeModeChanged,
    this.onDataMutated,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsDataModel? _cachedData;
  String _appVersion = AppConstants.appVersion;

  @override
  void initState() {
    super.initState();
    _load();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final version = await AndroidSmsChannel().getAppVersion();
    if (mounted && version != _appVersion) {
      setState(() => _appVersion = version);
    }
  }

  void _load() {
    context.read<SettingsBloc>().add(const FetchSettings());
  }

  ThemeMode _toThemeMode(String key) {
    switch (key) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  String _themeLabel(String key) {
    switch (key) {
      case 'light':
        return 'Light Theme';
      case 'dark':
        return 'Dark Theme';
      default:
        return 'System Default';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocConsumer<SettingsBloc, SettingsState>(
          listener: (context, state) {
            if (state is SettingsLoaded) {
              _cachedData = state.data;
            } else if (state is SettingsThemeUpdated) {
              widget.onThemeModeChanged(_toThemeMode(state.themeModeKey));
              CommonMethods.showAppSnackBar(context, state.message);
              _load();
            } else if (state is SettingsActionSuccess) {
              CommonMethods.showAppSnackBar(context, state.message);
              widget.onDataMutated?.call();
              _load();
            } else if (state is SettingsError) {
              CommonMethods.showAppSnackBar(
                context,
                state.errorMessage,
                isError: true,
              );
            }
          },
          builder: (context, state) {
            return Column(
              children: [
                const AppHeader(
                  title: 'Settings',
                  subtitle: 'Privacy, SMS detection, theme & backups',
                ),
                Expanded(child: _buildBody(context, state)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, SettingsState state) {
    if ((state is SettingsLoading || state is SettingsInitial) &&
        _cachedData == null) {
      return const LoadingSkeletonWidget(cardCount: 5);
    }
    if (state is SettingsError && _cachedData == null) {
      return ErrorStateWidget(message: state.errorMessage, onRetry: _load);
    }

    final data = state is SettingsLoaded ? state.data : _cachedData;
    if (data == null) return const SizedBox.shrink();

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 90.h),
      children: [
        // Profile Banner
        InkWell(
          onTap: () => _editNameDialog(data.userName),
          borderRadius: BorderRadius.circular(20.r),
          child: Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: AppColor.surface(context),
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(color: AppColor.divider(context)),
            ),
            child: Row(
              children: [
                Container(
                  width: 48.w,
                  height: 48.w,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColor.midnightNavy, AppColor.premiumBlue],
                    ),
                    borderRadius: BorderRadius.circular(15.r),
                  ),
                  child: Center(
                    child: appTextView(
                      CommonMethods.getInitials(data.userName),
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      appTextView(
                        data.userName,
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w700,
                        color: AppColor.primaryText(context),
                      ),
                      SizedBox(height: 2.h),
                      appTextView(
                        '${data.totalTransactions} txns • ${data.totalCategories} categories • ${data.totalBudgets} budgets',
                        fontSize: 11.5.sp,
                        color: AppColor.secondaryText(context),
                      ),
                      SizedBox(height: 2.h),
                      appTextView(
                        'Version $_appVersion',
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColor.secondaryText(context),
                      ),
                    ],
                  ),
                ),
                appButton(
                  onPressed: () => _editNameDialog(data.userName),
                  label: 'Edit',
                  variant: AppButtonVariant.secondary,
                  height: 34.h,
                  padding: EdgeInsets.symmetric(horizontal: 12.w),
                  fontSize: 12.sp,
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 16.h),

        // 1. Privacy
        _SectionTitle('Privacy'),
        _SectionCard(
          children: [
            _NavRow(
              icon: Icons.shield_outlined,
              iconColor: AppColor.electricEmerald,
              title: 'Local-Only Data Processing',
              subtitle: 'Zero cloud servers, no account, no internet',
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const PrivacyInfoSheet(),
                );
              },
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.sms_outlined,
              iconColor: AppColor.premiumBlue,
              title: 'SMS Permissions',
              subtitle: data.hasSmsPermission
                  ? 'Granted for bank alert scanning'
                  : 'Permission missing — tap to configure',
              onTap: () async {
                await AppRoute.push(context, const SmsTrackingPage());
                if (mounted) _load();
              },
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.enhanced_encryption_outlined,
              iconColor: AppColor.electricEmerald,
              title: 'Database Sandbox Status',
              subtitle: 'Private Android SQLite sandbox active',
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const PrivacyInfoSheet(),
                );
              },
            ),
          ],
        ),
        SizedBox(height: 16.h),

        // 2. Tracking
        _SectionTitle('Tracking'),
        _SectionCard(
          children: [
            _NavRow(
              icon: Icons.auto_awesome_outlined,
              iconColor: AppColor.electricEmerald,
              title: 'Automatic SMS Tracking & Senders',
              subtitle: data.autoTrackingEnabled
                  ? 'Active • Manage bank senders & scan'
                  : 'Paused • Tap to configure',
              onTap: () async {
                await AppRoute.push(context, const SmsTrackingPage());
                if (mounted) _load();
              },
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.schedule_rounded,
              iconColor: AppColor.premiumBlue,
              title: 'SMS Scanning Frequency',
              subtitle: data.scanFrequency,
              onTap: () => _pickScanFrequency(data.scanFrequency),
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.category_outlined,
              iconColor: AppColor.warningAmber,
              title: 'Manage Categories',
              subtitle: '${data.totalCategories} active expense categories',
              onTap: () async {
                await AppRoute.push(context, const CategoriesPage());
                if (mounted) _load();
              },
            ),
            Divider(height: 1.h),
            _ToggleRow(
              icon: Icons.notifications_active_outlined,
              title: 'Budget Limit Alerts',
              subtitle: 'Highlight categories nearing monthly limits',
              value: data.budgetAlertsEnabled,
              onChanged: (v) =>
                  context.read<SettingsBloc>().add(ToggleBudgetAlerts(v)),
            ),
          ],
        ),
        SizedBox(height: 16.h),

        // 3. Appearance
        _SectionTitle('Appearance'),
        _SectionCard(
          children: [
            _NavRow(
              icon: Icons.palette_outlined,
              iconColor: AppColor.premiumBlue,
              title: 'Theme Mode',
              subtitle: _themeLabel(data.themeModeKey),
              onTap: () async {
                final picked = await showModalBottomSheet<String>(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (_) =>
                      ThemePickerSheet(currentTheme: data.themeModeKey),
                );
                if (picked != null && context.mounted) {
                  context.read<SettingsBloc>().add(ChangeThemeMode(picked));
                }
              },
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.currency_rupee_rounded,
              iconColor: AppColor.electricEmerald,
              title: 'Currency Formatting',
              subtitle: data.currencyFormat == 'intl'
                  ? 'International (₹100,000)'
                  : 'Indian Numbering (₹1,00,000)',
              onTap: () {
                final next = data.currencyFormat == 'intl' ? 'indian' : 'intl';
                context.read<SettingsBloc>().add(ChangeCurrencyFormat(next));
              },
            ),
            Divider(height: 1.h),
            _ToggleRow(
              icon: Icons.account_balance_outlined,
              title: 'Show Tracked Balance Card',
              subtitle: 'Display when bank account data is present',
              value: data.showBalanceCard,
              onChanged: (v) =>
                  context.read<SettingsBloc>().add(ToggleShowBalanceCard(v)),
            ),
          ],
        ),
        SizedBox(height: 16.h),

        // 4. Data Management
        _SectionTitle('Data Management'),
        _SectionCard(
          children: [
            _NavRow(
              icon: Icons.backup_outlined,
              iconColor: AppColor.premiumBlue,
              title: 'Backup, Restore & Export CSV',
              subtitle:
                  '${data.backups.length} local snapshot(s) saved on device',
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => BackupManagerSheet(
                    backups: data.backups,
                    onCreateBackup: () => context.read<SettingsBloc>().add(
                      const CreateLocalBackup(),
                    ),
                    onExportCsv: () => context.read<SettingsBloc>().add(
                      const ExportTransactionsCsv(),
                    ),
                    onRestoreFile: (path, mode) async {
                      if (mode == ImportMode.replace) {
                        final ok = await CommonMethods.showConfirmDeleteDialog(
                          context,
                          title: 'Replace Existing Transactions?',
                          message: 'Replaces current transactions and budgets with this backup. Already-read SMS history is preserved.',
                          confirmLabel: 'Replace All',
                        );
                        if (!ok || !context.mounted) return;
                      }
                      context.read<SettingsBloc>().add(
                        RestoreLocalBackup(path, mode: mode),
                      );
                    },
                    onImportJson: (json, mode) async {
                      if (mode == ImportMode.replace) {
                        final ok = await CommonMethods.showConfirmDeleteDialog(
                          context,
                          title: 'Replace Existing Transactions?',
                          message: 'Replaces current transactions and budgets with the pasted data. Already-read SMS history is preserved.',
                          confirmLabel: 'Replace All',
                        );
                        if (!ok || !context.mounted) return;
                      }
                      context.read<SettingsBloc>().add(
                        RestoreBackupFromJson(json, mode: mode),
                      );
                    },
                    onPickAndRestore: (mode) async {
                      if (mode == ImportMode.replace) {
                        final ok = await CommonMethods.showConfirmDeleteDialog(
                          context,
                          title: 'Replace Existing Transactions?',
                          message: 'Replaces current transactions and budgets with the selected file. Already-read SMS history is preserved.',
                          confirmLabel: 'Replace All',
                        );
                        if (!ok || !context.mounted) return;
                      }
                      context.read<SettingsBloc>().add(
                        PickAndRestoreBackup(mode: mode),
                      );
                    },
                    onShareFile: (path) => context.read<SettingsBloc>().add(
                      ShareBackupFile(path),
                    ),
                  ),
                );
              },
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.replay_rounded,
              iconColor: AppColor.warningAmber,
              title: 'Reset Demo Dataset',
              subtitle: 'Restore clean sample INR transactions & budgets',
              onTap: () async {
                final ok = await CommonMethods.showConfirmDeleteDialog(
                  context,
                  title: 'Restore Demo Dataset?',
                  message: 'Replaces current local records with fresh realistic sample ₹ transactions.',
                  confirmLabel: 'Restore',
                );
                if (ok && context.mounted) {
                  context.read<SettingsBloc>().add(
                    const DeleteAllAppData(reseedSampleData: true),
                  );
                }
              },
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.delete_forever_outlined,
              iconColor: AppColor.expenseRed,
              title: 'Delete All Application Data',
              subtitle: 'Permanently wipe all local transactions & budgets',
              onTap: () async {
                final ok = await CommonMethods.showConfirmDeleteDialog(
                  context,
                  title: 'Delete All Local Data?',
                  message: 'This permanently erases all transactions, budgets, and SMS logs stored on this device.',
                );
                if (ok && context.mounted) {
                  context.read<SettingsBloc>().add(
                    const DeleteAllAppData(reseedSampleData: false),
                  );
                }
              },
            ),
          ],
        ),
        SizedBox(height: 16.h),

        // 5. About
        _SectionTitle('About'),
        _SectionCard(
          children: [
            _NavRow(
              icon: Icons.info_outline_rounded,
              iconColor: AppColor.premiumBlue,
              title: 'SpendTrack Info & Open-Source Licenses',
              subtitle: _appVersion,
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Colors.transparent,
                  builder: (_) => AboutInfoSheet(appVersion: _appVersion),
                );
              },
            ),
            Divider(height: 1.h),
            _NavRow(
              icon: Icons.slideshow_rounded,
              iconColor: AppColor.electricEmerald,
              title: 'Replay Onboarding Walkthrough',
              subtitle: 'Review privacy & SMS setup flow',
              onTap: () => AppRoute.push(context, const OnboardingPage()),
            ),
          ],
        ),
        SizedBox(height: 18.h),
        const Center(child: OfflinePrivacyBadge()),
      ],
    );
  }

  Future<void> _editNameDialog(String currentName) async {
    final ctrl = TextEditingController(text: currentName);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: appTextView(
          'Display Name',
          fontSize: 17.sp,
          fontWeight: FontWeight.w600,
          color: AppColor.primaryText(ctx),
        ),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Enter your name'),
        ),
        actions: [
          appButton(
            onPressed: () => Navigator.of(ctx).pop(),
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            height: 38.h,
          ),
          appButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            label: 'Save',
            height: 38.h,
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null && mounted) {
      context.read<SettingsBloc>().add(UpdateUserProfileName(saved));
    }
  }

  Future<void> _pickScanFrequency(String current) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
        decoration: BoxDecoration(
          color: AppColor.surface(ctx),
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
                  color: AppColor.divider(ctx),
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
            ),
            SizedBox(height: 16.h),
            appTextView(
              'SMS Scanning Frequency',
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: AppColor.primaryText(ctx),
            ),
            SizedBox(height: 12.h),
            ...AppConstants.scanFrequencies.map((freq) {
              final isSel = freq == current;
              return Padding(
                padding: EdgeInsets.only(bottom: 8.h),
                child: appButton(
                  onPressed: () => Navigator.of(ctx).pop(freq),
                  variant: AppButtonVariant.container,
                  borderColor: isSel
                      ? AppColor.electricEmerald
                      : AppColor.divider(ctx),
                  backgroundColor: isSel
                      ? AppColor.mintTint(ctx)
                      : AppColor.background(ctx),
                  padding: EdgeInsets.symmetric(
                    horizontal: 14.w,
                    vertical: 14.h,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: appTextView(
                          freq,
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w600,
                          color: AppColor.primaryText(ctx),
                        ),
                      ),
                      if (isSel)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 19.sp,
                          color: AppColor.electricEmerald,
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
    if (picked != null && mounted) {
      context.read<SettingsBloc>().add(ChangeScanFrequency(picked));
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 4.w, bottom: 8.h),
      child: appTextView(
        title,
        fontSize: 13.sp,
        fontWeight: FontWeight.w600,
        color: AppColor.secondaryText(context),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final List<Widget> children;

  const _SectionCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColor.divider(context)),
      ),
      child: Column(children: children),
    );
  }
}

class _NavRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _NavRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return appButton(
      onPressed: onTap,
      variant: AppButtonVariant.ghost,
      height: null,
      borderRadius: 16.r,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
      child: Row(
        children: [
          Container(
            width: 36.w,
            height: 36.w,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: Icon(icon, size: 18.sp, color: iconColor),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                appTextView(
                  title,
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColor.primaryText(context),
                ),
                SizedBox(height: 2.h),
                appTextView(
                  subtitle,
                  fontSize: 11.5.sp,
                  color: AppColor.secondaryText(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 18.sp,
            color: AppColor.secondaryText(context),
          ),
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
      child: Row(
        children: [
          Container(
            width: 36.w,
            height: 36.w,
            decoration: BoxDecoration(
              color: AppColor.blueTint(context),
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: Icon(icon, size: 18.sp, color: AppColor.premiumBlue),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                appTextView(
                  title,
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColor.primaryText(context),
                ),
                SizedBox(height: 2.h),
                appTextView(
                  subtitle,
                  fontSize: 11.5.sp,
                  color: AppColor.secondaryText(context),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: AppColor.electricEmerald,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
