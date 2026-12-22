import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../main.dart';
import '../../../service/local_service/settings/backup_local_service.dart';
import '../../../service/local_service/sms/android_sms_channel.dart';
import '../../../service/local_service/sms/sms_parser_engine.dart';
import '../../../service/local_service/sms_tracking/sms_tracking_local_service.dart';
import '../../../util/app_route.dart';
import '../../../util/app_sp.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_bottom_nav.dart';
import '../../widgets/app_button.dart';
import '../add_expense/add_expense_page.dart';
import '../budgets/budgets_page.dart';
import '../budgets/bloc/budgets_bloc.dart';
import '../home/bloc/home_bloc.dart';
import '../home/home_page.dart';
import '../insights/bloc/insights_bloc.dart';
import '../insights/insights_page.dart';
import '../settings/bloc/settings_bloc.dart';
import '../settings/settings_page.dart';
import '../transactions/bloc/transactions_bloc.dart';
import '../transactions/transactions_page.dart';

class MainShellPage extends StatefulWidget {
  const MainShellPage({super.key});

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  int _currentIndex = 0;
  late final AppLifecycleListener _lifecycleListener;
  StreamSubscription<RawSmsMessage>? _smsSub;
  final SmsTrackingLocalService _smsService = SmsTrackingLocalService();
  bool _checkedNotificationPrompt = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _onAppResumed);
    _listenForLiveSms();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _onAppResumed();
      }
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _smsSub?.cancel();
    super.dispose();
  }

  void _listenForLiveSms() {
    if (!Platform.isAndroid) return;
    try {
      _smsSub = AndroidSmsChannel().incomingSmsStream.listen((msg) async {
        if (!AppSp.isAutoTrackingEnabled) return;
        final saved = await _smsService.processIncomingSms(msg);
        if (saved != null && mounted) {
          _refreshAllData();
          CommonMethods.showAppSnackBar(
            context,
            'Auto-detected ${saved.merchant} (${CommonMethods.formatCurrency(saved.amount)})',
          );
        }
      }, onError: (_) {});
    } catch (_) {
      // Non-Android / widget test environment.
    }
  }

  Future<void> _onAppResumed() async {
    if (BackupLocalService.isRestoringOrRecentlyRestored) return;
    final smsChannel = AndroidSmsChannel();
    if (Platform.isAndroid) {
      final perm = await smsChannel.checkPermission();
      if (perm != SmsPermissionStatus.unavailable) {
        await AppSp.setSmsPermissionGranted(
          perm == SmsPermissionStatus.granted,
        );
      }
    }
    if (BackupLocalService.isRestoringOrRecentlyRestored) return;
    if (!AppSp.isAutoTrackingEnabled || !AppSp.isSmsPermissionGranted) return;

    if (Platform.isAndroid && !_checkedNotificationPrompt) {
      _checkedNotificationPrompt = true;
      final notifGranted = await smsChannel.checkNotificationPermission();
      if (!notifGranted) {
        await smsChannel.requestNotificationPermission();
      }
    }

    try {
      final pendingAdded = await _smsService.syncPendingIncomingSms();
      final result = await _smsService.scanSmsInbox(
        useFallbackIfEmpty: false,
        incremental: true,
      );
      final totalDetected = pendingAdded.length + result.detectedCount;
      if (totalDetected > 0 && mounted) {
        _refreshAllData();
        CommonMethods.showAppSnackBar(
          context,
          'Detected $totalDetected new bank SMS transaction(s)',
        );
      }
    } catch (_) {}
  }

  void _switchTab(int index) {
    if (_currentIndex == index) return;
    setState(() => _currentIndex = index);
    _refreshTab(index);
  }

  void _refreshTab(int index) {
    switch (index) {
      case 0:
        final homeBloc = context.read<HomeBloc>();
        homeBloc.add(FetchHomeDashboard(monthKey: homeBloc.activeMonthKey));
        break;
      case 1:
        final txBloc = context.read<TransactionsBloc>();
        txBloc.add(FetchTransactions(filter: txBloc.activeFilter));
        break;
      case 2:
        final budgetsBloc = context.read<BudgetsBloc>();
        budgetsBloc.add(FetchBudgets(monthKey: budgetsBloc.activeMonthKey));
        break;
      case 3:
        final insightsBloc = context.read<InsightsBloc>();
        insightsBloc.add(FetchInsights(period: insightsBloc.activePeriod));
        break;
      case 4:
        context.read<SettingsBloc>().add(const FetchSettings());
        break;
    }
  }

  Future<void> _openAddExpense() async {
    final saved = await AppRoute.push<bool>(context, const AddExpensePage());
    if (saved == true && mounted) {
      _refreshAllData();
    }
  }

  void _refreshAllData() {
    final homeBloc = context.read<HomeBloc>();
    final txBloc = context.read<TransactionsBloc>();
    final budgetsBloc = context.read<BudgetsBloc>();
    final insightsBloc = context.read<InsightsBloc>();

    homeBloc.add(FetchHomeDashboard(monthKey: homeBloc.activeMonthKey));
    txBloc.add(FetchTransactions(filter: txBloc.activeFilter));
    budgetsBloc.add(FetchBudgets(monthKey: budgetsBloc.activeMonthKey));
    insightsBloc.add(FetchInsights(period: insightsBloc.activePeriod));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          HomePage(onSwitchTab: _switchTab, onAddExpenseTap: _openAddExpense),
          const TransactionsPage(),
          const BudgetsPage(),
          const InsightsPage(),
          SettingsPage(
            onThemeModeChanged: (mode) {
              SpendTrackApp.themeModeNotifier.value = mode;
            },
            onDataMutated: _refreshAllData,
          ),
        ],
      ),
      floatingActionButton: _currentIndex == 0
          ? appButton(
              onPressed: _openAddExpense,
              variant: AppButtonVariant.fab,
              icon: Icons.add_rounded,
              label: 'Add Expense',
              height: 52.h,
              padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 12.h),
              tooltip: 'Add Manual Expense',
            )
          : null,
      bottomNavigationBar: AppBottomNav(
        currentIndex: _currentIndex,
        onTap: _switchTab,
      ),
    );
  }
}
