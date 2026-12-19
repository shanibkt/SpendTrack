import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/insights/insights_summary_model.dart';
import '../../../util/app_color.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/category_icon_badge.dart';
import '../../widgets/chart_container.dart';
import '../../widgets/custom_charts.dart';
import '../../widgets/error_state_widget.dart';
import '../../widgets/financial_summary_card.dart';
import '../../widgets/loading_skeleton_widget.dart';
import 'bloc/insights_bloc.dart';

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key});

  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  InsightsPeriod _period = InsightsPeriod.monthly;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    context.read<InsightsBloc>().add(FetchInsights(period: _period));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: Column(
          children: [
            const AppHeader(
              title: 'Insights & Analytics',
              subtitle: 'Computed strictly from on-device records',
            ),

            // Period Selector
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 10.h),
              child: Row(
                children:
                    [
                      (InsightsPeriod.daily, 'Daily'),
                      (InsightsPeriod.weekly, 'Weekly'),
                      (InsightsPeriod.monthly, 'Monthly'),
                      (InsightsPeriod.yearly, 'Yearly'),
                    ].map((entry) {
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 3.w),
                          child: appButton(
                            onPressed: () {
                              setState(() => _period = entry.$1);
                              _load();
                            },
                            label: entry.$2,
                            variant: AppButtonVariant.chip,
                            isSelected: _period == entry.$1,
                            padding: EdgeInsets.symmetric(horizontal: 4.w),
                          ),
                        ),
                      );
                    }).toList(),
              ),
            ),

            Expanded(
              child: BlocBuilder<InsightsBloc, InsightsState>(
                builder: (context, state) {
                  if (state is InsightsLoading || state is InsightsInitial) {
                    return const LoadingSkeletonWidget(cardCount: 5);
                  }
                  if (state is InsightsError) {
                    return ErrorStateWidget(
                      message: state.errorMessage,
                      onRetry: _load,
                    );
                  }
                  if (state is! InsightsLoaded) return const SizedBox.shrink();

                  final data = state.summary;

                  return RefreshIndicator(
                    color: AppColor.electricEmerald,
                    onRefresh: () async => _load(),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 90.h),
                      children: [
                        // Time Horizon Expense Snapshots (Daily, Weekly, Monthly, Yearly)
                        Row(
                          children: [
                            Expanded(
                              child: FinancialSummaryCard(
                                label: 'Today',
                                amount: data.dailyExpenses,
                                icon: Icons.today_rounded,
                                accentColor: AppColor.premiumBlue,
                                iconBgColor: AppColor.blueTint(context),
                              ),
                            ),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: FinancialSummaryCard(
                                label: '7-Day Spend',
                                amount: data.weeklyExpenses,
                                icon: Icons.view_week_rounded,
                                accentColor: AppColor.warningAmber,
                                iconBgColor: AppColor.warningTint(context),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 10.h),
                        Row(
                          children: [
                            Expanded(
                              child: FinancialSummaryCard(
                                label: 'This Month',
                                amount: data.monthlyExpenses,
                                icon: Icons.calendar_month_rounded,
                                accentColor: AppColor.expenseRed,
                                iconBgColor: AppColor.expenseTint(context),
                                compact: data.monthlyExpenses >= 100000,
                              ),
                            ),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: FinancialSummaryCard(
                                label: 'This Year',
                                amount: data.yearlyExpenses,
                                icon: Icons.date_range_rounded,
                                accentColor: AppColor.electricEmerald,
                                iconBgColor: AppColor.mintTint(context),
                                compact: data.yearlyExpenses >= 100000,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 14.h),

                        // Key Metrics: Avg Daily Spend & Monthly Savings Rate
                        Container(
                          padding: EdgeInsets.all(16.w),
                          decoration: BoxDecoration(
                            color: AppColor.surface(context),
                            borderRadius: BorderRadius.circular(18.r),
                            border: Border.all(
                              color: AppColor.divider(context),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    appTextView(
                                      'Avg. Daily Expenditure',
                                      fontSize: 11.5.sp,
                                      color: AppColor.secondaryText(context),
                                    ),
                                    SizedBox(height: 4.h),
                                    appTextView(
                                      CommonMethods.formatCurrency(
                                        data.averageDailySpend,
                                      ),
                                      fontSize: 18.sp,
                                      fontWeight: FontWeight.w700,
                                      color: AppColor.primaryText(context),
                                      tabularFigures: true,
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 36.h,
                                color: AppColor.divider(context),
                              ),
                              SizedBox(width: 16.w),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    appTextView(
                                      'Monthly Savings Rate',
                                      fontSize: 11.5.sp,
                                      color: AppColor.secondaryText(context),
                                    ),
                                    SizedBox(height: 4.h),
                                    appTextView(
                                      '${data.monthlySavingsRate.toStringAsFixed(1)}%',
                                      fontSize: 18.sp,
                                      fontWeight: FontWeight.w700,
                                      color: data.monthlySavingsRate >= 0
                                          ? AppColor.electricEmerald
                                          : AppColor.expenseRed,
                                      tabularFigures: true,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Spending Trend Chart
                        ChartContainer(
                          title: 'Spending Trend',
                          subtitle:
                              'Actual ${_period.name} cash outflow timeline',
                          child: AnimatedSpendingAreaChart(
                            points: data.trendSeries,
                            lineColor: AppColor.electricEmerald,
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Income vs Expenses Comparison
                        ChartContainer(
                          title: 'Income vs Expenses',
                          subtitle:
                              'Inflow ${CommonMethods.formatCurrency(data.periodIncome, compact: true)} vs Outflow ${CommonMethods.formatCurrency(data.periodExpenses, compact: true)}',
                          child: IncomeExpenseBarChart(
                            points: data.trendSeries,
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Category Breakdown Donut
                        ChartContainer(
                          title: 'Category Breakdown',
                          subtitle: 'Distribution across active categories',
                          child: CategoryDonutChart(
                            categories: data.categoryBreakdown,
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Top Merchants
                        Container(
                          padding: EdgeInsets.all(16.w),
                          decoration: BoxDecoration(
                            color: AppColor.surface(context),
                            borderRadius: BorderRadius.circular(20.r),
                            border: Border.all(
                              color: AppColor.divider(context),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              appTextView(
                                'Top Merchants',
                                fontSize: 15.5.sp,
                                fontWeight: FontWeight.w600,
                                color: AppColor.primaryText(context),
                              ),
                              SizedBox(height: 12.h),
                              if (data.topMerchants.isEmpty)
                                appTextView(
                                  'No merchant spending recorded in this period.',
                                  fontSize: 12.5.sp,
                                  color: AppColor.secondaryText(context),
                                )
                              else
                                ...data.topMerchants.map(
                                  (m) => Padding(
                                    padding: EdgeInsets.only(bottom: 10.h),
                                    child: Row(
                                      children: [
                                        CategoryIconBadge(
                                          iconKey: m.iconKey,
                                          colorHex: m.colorHex,
                                          size: 38,
                                          iconSize: 18,
                                        ),
                                        SizedBox(width: 12.w),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              appTextView(
                                                m.merchant,
                                                fontSize: 13.5.sp,
                                                fontWeight: FontWeight.w600,
                                                color: AppColor.primaryText(
                                                  context,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              appTextView(
                                                '${m.categoryName} • ${m.transactionCount} txns',
                                                fontSize: 11.sp,
                                                color: AppColor.secondaryText(
                                                  context,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        appTextView(
                                          CommonMethods.formatCurrency(
                                            m.totalAmount,
                                          ),
                                          fontSize: 13.5.sp,
                                          fontWeight: FontWeight.w700,
                                          color: AppColor.primaryText(context),
                                          tabularFigures: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Highest Spending Days
                        Container(
                          padding: EdgeInsets.all(16.w),
                          decoration: BoxDecoration(
                            color: AppColor.surface(context),
                            borderRadius: BorderRadius.circular(20.r),
                            border: Border.all(
                              color: AppColor.divider(context),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              appTextView(
                                'Highest Spending Days',
                                fontSize: 15.5.sp,
                                fontWeight: FontWeight.w600,
                                color: AppColor.primaryText(context),
                              ),
                              SizedBox(height: 12.h),
                              if (data.highestSpendingDays.isEmpty)
                                appTextView(
                                  'No expense days recorded yet.',
                                  fontSize: 12.5.sp,
                                  color: AppColor.secondaryText(context),
                                )
                              else
                                ...data.highestSpendingDays.map(
                                  (day) => Padding(
                                    padding: EdgeInsets.only(bottom: 10.h),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 8.w,
                                              height: 8.w,
                                              decoration: const BoxDecoration(
                                                color: AppColor.expenseRed,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            SizedBox(width: 10.w),
                                            appTextView(
                                              CommonMethods.formatDate(
                                                day.date,
                                              ),
                                              fontSize: 13.sp,
                                              fontWeight: FontWeight.w600,
                                              color: AppColor.primaryText(
                                                context,
                                              ),
                                            ),
                                            SizedBox(width: 6.w),
                                            appTextView(
                                              '(${day.transactionCount} txns)',
                                              fontSize: 11.sp,
                                              color: AppColor.secondaryText(
                                                context,
                                              ),
                                            ),
                                          ],
                                        ),
                                        appTextView(
                                          CommonMethods.formatCurrency(
                                            day.totalAmount,
                                          ),
                                          fontSize: 13.5.sp,
                                          fontWeight: FontWeight.w700,
                                          color: AppColor.expenseRed,
                                          tabularFigures: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
