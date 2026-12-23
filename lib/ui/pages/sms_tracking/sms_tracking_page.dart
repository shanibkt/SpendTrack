import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/sms_tracking/sms_log_model.dart';
import '../../../util/app_color.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/error_state_widget.dart';
import '../../widgets/loading_skeleton_widget.dart';
import '../../widgets/offline_privacy_badge.dart';
import '../../widgets/permission_explanation_card.dart';
import '../../widgets/tracking_status_pill.dart';
import 'bloc/sms_tracking_bloc.dart';
import 'widgets/sms_tracking_sheets.dart';

class SmsTrackingPage extends StatefulWidget {
  const SmsTrackingPage({super.key});

  @override
  State<SmsTrackingPage> createState() => _SmsTrackingPageState();
}

class _SmsTrackingPageState extends State<SmsTrackingPage> {
  SmsTrackingOverview? _cachedOverview;
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) _load();
      },
    );
    _load();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _load() {
    context.read<SmsTrackingBloc>().add(const FetchSmsTrackingStatus());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocConsumer<SmsTrackingBloc, SmsTrackingState>(
          listener: (context, state) {
            if (state is SmsTrackingLoaded) {
              _cachedOverview = state.overview;
            } else if (state is SmsTrackingActionSuccess) {
              CommonMethods.showAppSnackBar(context, state.message);
              _load();
            } else if (state is SmsTrackingScanCompleted) {
              final r = state.result;
              final parts = <String>['${r.detectedCount} new'];
              if (r.linkedCount > 0) {
                parts.add('${r.linkedCount} linked');
              }
              final otherDupes = r.duplicateCount - r.linkedCount;
              if (otherDupes > 0) {
                parts.add('$otherDupes duplicate');
              }
              if (r.skippedAlreadyReadCount > 0) {
                parts.add('${r.skippedAlreadyReadCount} already read');
              }
              CommonMethods.showAppSnackBar(
                context,
                'Scan complete: ${parts.join(', ')}',
              );
              _load();
            } else if (state is SmsTrackingError) {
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
                  title: 'Automatic SMS Tracking',
                  subtitle: 'On-device bank SMS detection engine',
                  showBack: true,
                ),
                Expanded(child: _buildBody(context, state)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, SmsTrackingState state) {
    if ((state is SmsTrackingLoading || state is SmsTrackingInitial) &&
        _cachedOverview == null) {
      return const LoadingSkeletonWidget(cardCount: 4);
    }

    if (state is SmsTrackingError && _cachedOverview == null) {
      return ErrorStateWidget(message: state.errorMessage, onRetry: _load);
    }

    final overview = state is SmsTrackingLoaded
        ? state.overview
        : _cachedOverview;
    if (overview == null) return const SizedBox.shrink();

    final isScanning = state is SmsTrackingScanning;
    final scanProgress = state is SmsTrackingScanning ? state.progress : 0.0;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 28.h),
      children: [
        // Live Status Card
        Container(
          padding: EdgeInsets.all(18.w),
          decoration: BoxDecoration(
            color: AppColor.surface(context),
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(color: AppColor.divider(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TrackingStatusPill(
                    isActive:
                        overview.autoTrackingEnabled &&
                        overview.hasSmsPermission,
                    label:
                        overview.autoTrackingEnabled &&
                            overview.hasSmsPermission
                        ? 'Automatic tracking active'
                        : 'Automatic tracking paused',
                  ),
                  const Spacer(),
                  Switch(
                    value: overview.autoTrackingEnabled,
                    activeThumbColor: AppColor.electricEmerald,
                    onChanged: (val) {
                      context.read<SmsTrackingBloc>().add(
                        ToggleAutoTracking(val),
                      );
                    },
                  ),
                ],
              ),
              SizedBox(height: 10.h),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  appTextView(
                    'SMS Permission: ${overview.hasSmsPermission ? 'Granted' : 'Required'}',
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.w600,
                    color: overview.hasSmsPermission
                        ? AppColor.incomeGreen
                        : AppColor.warningAmber,
                  ),
                  appTextView(
                    'Last scan: ${CommonMethods.formatTimeAgo(overview.lastScanAt)}',
                    fontSize: 11.5.sp,
                    color: AppColor.secondaryText(context),
                  ),
                ],
              ),
              if (isScanning) ...[
                SizedBox(height: 14.h),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8.r),
                  child: LinearProgressIndicator(
                    value: scanProgress > 0 ? scanProgress : null,
                    minHeight: 7.h,
                    backgroundColor: AppColor.divider(context),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColor.electricEmerald,
                    ),
                  ),
                ),
                SizedBox(height: 6.h),
                appTextView(
                  'Scanning SMS (${state.processed}/${state.total}) • ${state.detected} new transactions',
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColor.electricEmerald,
                ),
              ],
              SizedBox(height: 14.h),
              Row(
                children: [
                  Expanded(
                    child: appButton(
                      onPressed: isScanning
                          ? null
                          : () => context.read<SmsTrackingBloc>().add(
                              const RunSmsScan(),
                            ),
                      label: isScanning ? 'Scanning...' : 'Scan Messages',
                      icon: Icons.document_scanner_rounded,
                      isLoading: isScanning,
                    ),
                  ),
                  SizedBox(width: 10.w),
                  appButton(
                    onPressed: () {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => TestSmsParserSheet(
                          onSubmit: (sender, body, save) {
                            context.read<SmsTrackingBloc>().add(
                              TestCustomSmsParse(
                                sender: sender,
                                body: body,
                                saveIfValid: save,
                              ),
                            );
                          },
                        ),
                      );
                    },
                    label: 'Test SMS',
                    variant: AppButtonVariant.secondary,
                  ),
                ],
              ),
              SizedBox(height: 10.h),
              appButton(
                onPressed: isScanning
                    ? null
                    : () => context.read<SmsTrackingBloc>().add(
                        const RunSmsScan(scanAll: true),
                      ),
                label: isScanning
                    ? 'Analyzing All Messages...'
                    : 'Analyze All Existing Messages (No Limit)',
                icon: Icons.all_inbox_rounded,
                variant: AppButtonVariant.outlined,
                width: double.infinity,
              ),
            ],
          ),
        ),
        SizedBox(height: 14.h),

        if (!overview.hasSmsPermission || state is SmsTrackingPermissionDenied)
          Padding(
            padding: EdgeInsets.only(bottom: 14.h),
            child: PermissionExplanationCard(
              title: 'SMS Permission Required for Live Inbox Scan',
              description: 'Grant Android READ_SMS access so SpendTrack can automatically scan incoming bank & UPI SMS alerts.',
              assurances: const [
                'Processed strictly on your device — zero internet usage',
                'Only financial alerts are extracted; OTPs are ignored',
              ],
              primaryLabel:
                  state is SmsTrackingPermissionDenied && state.isPermanent
                  ? 'Open Android Settings'
                  : 'Grant SMS Permission',
              onPrimaryTap: () {
                if (state is SmsTrackingPermissionDenied && state.isPermanent) {
                  context.read<SmsTrackingBloc>().add(
                    const OpenSmsTrackingSettings(),
                  );
                } else {
                  context.read<SmsTrackingBloc>().add(
                    const RequestSmsTrackingPermission(),
                  );
                }
              },
            ),
          ),

        if (overview.hasSmsPermission && !overview.hasNotificationPermission)
          Padding(
            padding: EdgeInsets.only(bottom: 14.h),
            child: PermissionExplanationCard(
              title: 'Enable Transaction Notifications',
              description: 'Allow notifications so SpendTrack can alert you immediately when a bank debit or credit SMS arrives.',
              assurances: const [
                'Instant offline notification when money is debited or credited',
                'Tap any alert to view the transaction in SpendTrack',
              ],
              primaryLabel: 'Allow Notifications',
              onPrimaryTap: () {
                context.read<SmsTrackingBloc>().add(
                  const RequestNotificationTrackingPermission(),
                );
              },
            ),
          ),

        // 2x2 Metrics Grid
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Messages Analyzed',
                value: '${overview.totalAnalyzed}',
                color: AppColor.premiumBlue,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _StatTile(
                label: 'Valid Transactions',
                value: '${overview.validTransactions}',
                color: AppColor.electricEmerald,
              ),
            ),
          ],
        ),
        SizedBox(height: 10.h),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'Ignored (OTP/Promo)',
                value: '${overview.ignoredMessages}',
                color: AppColor.secondaryText(context),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _StatTile(
                label: 'Unrecognized Alerts',
                value: '${overview.unrecognizedMessages}',
                color: AppColor.warningAmber,
              ),
            ),
          ],
        ),
        SizedBox(height: 16.h),

        // Detection Settings & Lists
        Container(
          padding: EdgeInsets.all(16.w),
          decoration: BoxDecoration(
            color: AppColor.surface(context),
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(color: AppColor.divider(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              appTextView(
                'Detection Preferences',
                fontSize: 15.sp,
                fontWeight: FontWeight.w600,
                color: AppColor.primaryText(context),
              ),
              SizedBox(height: 10.h),
              _SwitchTile(
                title: 'Detect Self-Transfers',
                subtitle: 'Categorize own-account IMPS/NEFT as Transfers',
                value: overview.detectTransfers,
                onChanged: (v) => context.read<SmsTrackingBloc>().add(
                  ToggleDetectionPreferences(detectTransfers: v),
                ),
              ),
              Divider(height: 16.h),
              _SwitchTile(
                title: 'Detect Refunds & Cashbacks',
                subtitle: 'Identify reversal credits separately from salary',
                value: overview.detectRefunds,
                onChanged: (v) => context.read<SmsTrackingBloc>().add(
                  ToggleDetectionPreferences(detectRefunds: v),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 14.h),

        // Supported Senders & Unrecognized Messages Links
        appButton(
          onPressed: () {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) => SupportedSendersSheet(
                senders: overview.senders,
                onToggle: (id, enabled) => context.read<SmsTrackingBloc>().add(
                  ToggleBankSender(id: id, enabled: enabled),
                ),
                onAddSender: (code, name) => context
                    .read<SmsTrackingBloc>()
                    .add(AddCustomBankSender(senderCode: code, bankName: name)),
              ),
            );
          },
          variant: AppButtonVariant.container,
          width: double.infinity,
          padding: EdgeInsets.all(15.w),
          child: Row(
            children: [
              Icon(
                Icons.account_balance_outlined,
                color: AppColor.premiumBlue,
                size: 20.sp,
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    appTextView(
                      'Supported Bank Sender IDs',
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColor.primaryText(context),
                    ),
                    appTextView(
                      '${overview.senders.where((s) => s.isEnabled).length} of ${overview.senders.length} senders active',
                      fontSize: 11.5.sp,
                      color: AppColor.secondaryText(context),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColor.secondaryText(context),
              ),
            ],
          ),
        ),
        SizedBox(height: 10.h),
        appButton(
          onPressed: () {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (_) =>
                  UnrecognizedSmsSheet(logs: overview.unrecognizedLogs),
            );
          },
          variant: AppButtonVariant.container,
          width: double.infinity,
          padding: EdgeInsets.all(15.w),
          child: Row(
            children: [
              Icon(
                Icons.help_outline_rounded,
                color: AppColor.warningAmber,
                size: 20.sp,
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    appTextView(
                      'View Unrecognized Messages',
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColor.primaryText(context),
                    ),
                    appTextView(
                      '${overview.unrecognizedLogs.length} non-standard alerts logged',
                      fontSize: 11.5.sp,
                      color: AppColor.secondaryText(context),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColor.secondaryText(context),
              ),
            ],
          ),
        ),
        SizedBox(height: 16.h),
        const Center(child: OfflinePrivacyBadge()),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColor.divider(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          appTextView(
            value,
            fontSize: 22.sp,
            fontWeight: FontWeight.w700,
            color: color,
            tabularFigures: true,
          ),
          SizedBox(height: 4.h),
          appTextView(
            label,
            fontSize: 11.5.sp,
            fontWeight: FontWeight.w500,
            color: AppColor.secondaryText(context),
          ),
        ],
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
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
    );
  }
}
