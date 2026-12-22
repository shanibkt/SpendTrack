import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/dashboard/dashboard_summary_model.dart';
import '../../../util/app_color.dart';
import '../../../util/app_route.dart';
import '../../../util/app_sp.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/chart_container.dart';
import '../../widgets/custom_charts.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/error_state_widget.dart';
import '../../widgets/financial_summary_card.dart';
import '../../widgets/loading_skeleton_widget.dart';
import '../../widgets/transaction_card.dart';
import '../categories/categories_page.dart';
import '../settings/bloc/settings_bloc.dart';
import '../sms_tracking/sms_tracking_page.dart';
import '../transaction_detail/transaction_detail_page.dart';
import 'bloc/home_bloc.dart';
import 'widgets/home_hero_card.dart';
import 'widgets/home_tracking_banner.dart';

class HomePage extends StatefulWidget {
  final ValueChanged<int> onSwitchTab;
  final VoidCallback onAddExpenseTap;

  const HomePage({
    super.key,
    required this.onSwitchTab,
    required this.onAddExpenseTap,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _selectedMonthKey = CommonMethods.currentMonthKey();

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  void _loadDashboard() {
    context.read<HomeBloc>().add(
      FetchHomeDashboard(monthKey: _selectedMonthKey),
    );
  }

  void _changeMonth(String nextKey) {
    setState(() => _selectedMonthKey = nextKey);
    _loadDashboard();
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
          autofocus: true,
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
    if (saved != null && saved.trim().isNotEmpty && mounted) {
      context.read<SettingsBloc>().add(UpdateUserProfileName(saved));
      setState(() {});
      CommonMethods.showAppSnackBar(context, 'Display name updated successfully');
      _loadDashboard();
    }
  }

  @override
  Widget build(BuildContext context) {
    final userName = AppSp.userName;
    final initials = CommonMethods.getInitials(userName);
    final currentMonth = CommonMethods.currentMonthKey();

    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocBuilder<HomeBloc, HomeState>(
          builder: (context, state) {
            if (state is HomeLoading || state is HomeInitial) {
              return const LoadingSkeletonWidget(cardCount: 5);
            }
            if (state is HomeError) {
              return ErrorStateWidget(
                message: state.errorMessage,
                onRetry: _loadDashboard,
              );
            }
            if (state is! HomeLoaded) {
              return const SizedBox.shrink();
            }

            final summary = state.summary;
            final catByName = {for (final c in state.categories) c.name: c};
            final isLoading = state.isLoading;

            return RefreshIndicator(
              color: AppColor.electricEmerald,
              onRefresh: () async => _loadDashboard(),
              child: Stack(
                children: [
                  ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 100.h),
                    children: [
                  // Header
                  _HomeHeader(
                    initials: initials,
                    userName: userName,
                    onProfileTap: () => _editNameDialog(userName),
                    onTrackingTap: () async {
                      await AppRoute.push(context, const SmsTrackingPage());
                      if (mounted) _loadDashboard();
                    },
                    onSettingsTap: () => widget.onSwitchTab(4),
                  ),
                  SizedBox(height: 14.h),

                  // Automatic Tracking Status Banner
                  HomeTrackingBanner(
                    isActive: summary.autoTrackingActive,
                    detectedCount: summary.detectedSmsTransactions,
                    lastScanTime: summary.lastScanTime,
                    onTap: () async {
                      await AppRoute.push(context, const SmsTrackingPage());
                      if (mounted) _loadDashboard();
                    },
                  ),
                  SizedBox(height: 14.h),

                  // Prominent Monthly Expense Hero Card
                  HomeHeroExpenseCard(
                    summary: summary,
                    canGoNext: _selectedMonthKey != currentMonth,
                    onPreviousMonth: () => _changeMonth(
                      CommonMethods.previousMonthKey(_selectedMonthKey),
                    ),
                    onNextMonth: () => _changeMonth(
                      CommonMethods.nextMonthKey(_selectedMonthKey),
                    ),
                  ),
                  SizedBox(height: 14.h),

                  // Financial Summary Cards (Income, Expenses, Savings, Optional Balance)
                  _buildSummaryGrid(context, summary),
                  SizedBox(height: 16.h),

                  // Income vs Expense Comparison
                  ChartContainer(
                    title: 'Income vs Expenses',
                    subtitle: '7-day cashflow summary',
                    child: IncomeExpenseBarChart(points: summary.weeklySeries),
                  ),
                  SizedBox(height: 16.h),

                  // Category-wise Spending Donut Chart
                  ChartContainer(
                    title: 'Category Breakdown',
                    subtitle: CommonMethods.formatMonthYear(summary.monthKey),
                    trailing: appButton(
                      onPressed: () async {
                        await AppRoute.push(context, const CategoriesPage());
                        if (mounted) _loadDashboard();
                      },
                      label: 'Manage',
                      variant: AppButtonVariant.ghost,
                      height: 32.h,
                      padding: EdgeInsets.symmetric(horizontal: 10.w),
                      fontSize: 12.sp,
                      foregroundColor: AppColor.premiumBlue,
                    ),
                    child: CategoryDonutChart(
                      categories: summary.categoryBreakdown,
                    ),
                  ),
                  SizedBox(height: 18.h),

                  // Recent Transactions
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: appTextView(
                          'Recent Transactions',
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w600,
                          color: AppColor.primaryText(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: 8.w),
                      appButton(
                        onPressed: () => widget.onSwitchTab(1),
                        label: 'View All',
                        variant: AppButtonVariant.ghost,
                        height: 32.h,
                        padding: EdgeInsets.symmetric(horizontal: 8.w),
                        fontSize: 12.5.sp,
                        foregroundColor: AppColor.premiumBlue,
                      ),
                    ],
                  ),
                  SizedBox(height: 10.h),

                  if (summary.recentTransactions.isEmpty)
                    EmptyStateWidget(
                      icon: Icons.receipt_long_outlined,
                      title: 'No transactions yet',
                      message: 'Add a manual expense or scan your bank SMS inbox to populate your offline ledger.',
                      actionLabel: 'Add Expense',
                      onAction: widget.onAddExpenseTap,
                    )
                  else
                    ...summary.recentTransactions.map((tx) {
                      final CategoryModel? cat = catByName[tx.categoryName];
                      return Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: TransactionCard(
                          transaction: tx,
                          categoryIconKey: cat?.iconKey ?? 'other',
                          categoryColorHex: cat?.colorHex ?? '#8791A3',
                          onTap: () async {
                            if (tx.id == null) return;
                            await AppRoute.push(
                              context,
                              TransactionDetailPage(transactionId: tx.id!),
                            );
                            if (mounted) _loadDashboard();
                          },
                        ),
                      );
                    }),
                ],
              ),
                  if (isLoading)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: LinearProgressIndicator(
                        backgroundColor: Colors.transparent,
                        color: AppColor.electricEmerald,
                        minHeight: 2.h,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummaryGrid(
    BuildContext context,
    DashboardSummaryModel summary,
  ) {
    final savingsPositive = summary.monthlySavings >= 0;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: FinancialSummaryCard(
                label: 'Monthly Income',
                amount: summary.monthlyIncome,
                icon: Icons.south_west_rounded,
                accentColor: AppColor.incomeGreen,
                iconBgColor: AppColor.mintTint(context),
                compact: summary.monthlyIncome >= 100000,
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: FinancialSummaryCard(
                label: 'Monthly Expenses',
                amount: summary.monthlyExpense,
                icon: Icons.north_east_rounded,
                accentColor: AppColor.expenseRed,
                iconBgColor: AppColor.expenseTint(context),
                compact: summary.monthlyExpense >= 100000,
              ),
            ),
          ],
        ),
        SizedBox(height: 12.h),
        Row(
          children: [
            Expanded(
              child: FinancialSummaryCard(
                label: 'Net Savings',
                amount: summary.monthlySavings,
                icon: Icons.savings_rounded,
                accentColor: savingsPositive
                    ? AppColor.electricEmerald
                    : AppColor.expenseRed,
                iconBgColor: savingsPositive
                    ? AppColor.mintTint(context)
                    : AppColor.expenseTint(context),
                subtitle: summary.monthlyIncome > 0
                    ? '${((summary.monthlySavings / summary.monthlyIncome) * 100).toStringAsFixed(0)}% saved'
                    : null,
              ),
            ),
            if (summary.availableBalance != null) ...[
              SizedBox(width: 12.w),
              Expanded(
                child: FinancialSummaryCard(
                  label: 'Tracked Balance',
                  amount: summary.availableBalance!,
                  icon: Icons.account_balance_rounded,
                  accentColor: AppColor.premiumBlue,
                  iconBgColor: AppColor.blueTint(context),
                  subtitle: 'Detected accounts',
                  compact: summary.availableBalance! >= 100000,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _HomeHeader extends StatelessWidget {
  final String initials;
  final String userName;
  final VoidCallback onTrackingTap;
  final VoidCallback onSettingsTap;
  final VoidCallback onProfileTap;

  const _HomeHeader({
    required this.initials,
    required this.userName,
    required this.onTrackingTap,
    required this.onSettingsTap,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: onProfileTap,
            borderRadius: BorderRadius.circular(14.r),
            child: Row(
              children: [
                Container(
                  width: 44.w,
                  height: 44.w,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColor.midnightNavy, AppColor.premiumBlue],
                    ),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Center(
                    child: appTextView(
                      initials,
                      fontSize: 15.sp,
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
                        'Good morning!',
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColor.secondaryText(context),
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: appTextView(
                              userName,
                              fontSize: 18.sp,
                              fontWeight: FontWeight.w700,
                              color: AppColor.primaryText(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          SizedBox(width: 4.w),
                          Icon(
                            Icons.edit_rounded,
                            size: 14.sp,
                            color: AppColor.secondaryText(context),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 8.w),
        appButton(
          onPressed: onTrackingTap,
          variant: AppButtonVariant.container,
          width: 42.w,
          height: 42.w,
          padding: EdgeInsets.zero,
          borderRadius: 13.r,
          tooltip: 'SMS Tracking & Alerts',
          child: Icon(
            Icons.notifications_none_rounded,
            size: 20.sp,
            color: AppColor.primaryText(context),
          ),
        ),
        SizedBox(width: 8.w),
        appButton(
          onPressed: onSettingsTap,
          variant: AppButtonVariant.container,
          width: 42.w,
          height: 42.w,
          padding: EdgeInsets.zero,
          borderRadius: 13.r,
          tooltip: 'Settings',
          child: Icon(
            Icons.tune_rounded,
            size: 19.sp,
            color: AppColor.primaryText(context),
          ),
        ),
      ],
    );
  }
}
