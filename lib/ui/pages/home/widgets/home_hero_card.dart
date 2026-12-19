import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/dashboard/dashboard_summary_model.dart';
import '../../../../util/app_color.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/animated_amount_text.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';

class HomeHeroExpenseCard extends StatelessWidget {
  final DashboardSummaryModel summary;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final bool canGoNext;

  const HomeHeroExpenseCard({
    super.key,
    required this.summary,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.canGoNext,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final isDecrease = summary.expenseChangePercent <= 0;
    final pctAbs = summary.expenseChangePercent.abs().toStringAsFixed(1);
    final ratio = summary.spendingBudgetRatio;
    final hasBudget = summary.totalBudgetLimit > 0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20.w),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColor.midnightNavy, Color(0xFF192745)],
        ),
        borderRadius: BorderRadius.circular(24.r),
        boxShadow: [
          BoxShadow(
            color: AppColor.midnightNavy.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: Month selector + Available Balance pill (if supported account data exists)
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 3.h),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      appButton(
                        onPressed: onPreviousMonth,
                        variant: AppButtonVariant.ghost,
                        width: 28.w,
                        height: 28.w,
                        padding: EdgeInsets.zero,
                        child: Icon(
                          Icons.chevron_left_rounded,
                          size: 18.sp,
                          color: Colors.white,
                        ),
                      ),
                      Flexible(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4.w),
                          child: AnimatedSwitcher(
                            duration: disableAnim
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            child: appTextView(
                              CommonMethods.formatMonthYear(summary.monthKey),
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      appButton(
                        onPressed: canGoNext ? onNextMonth : null,
                        isDisabled: !canGoNext,
                        variant: AppButtonVariant.ghost,
                        width: 28.w,
                        height: 28.w,
                        padding: EdgeInsets.zero,
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 18.sp,
                          color: canGoNext ? Colors.white : Colors.white38,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              if (summary.availableBalance != null)
                Flexible(
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 10.w,
                      vertical: 5.h,
                    ),
                    decoration: BoxDecoration(
                      color: AppColor.electricEmerald.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20.r),
                    ),
                    child: appTextView(
                      'Bal ${CommonMethods.formatCurrency(summary.availableBalance!, compact: true)}',
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColor.electricEmerald,
                      tabularFigures: true,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 18.h),
          appTextView(
            'Total Monthly Expenses',
            fontSize: 12.5.sp,
            fontWeight: FontWeight.w500,
            color: Colors.white70,
          ),
          SizedBox(height: 6.h),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AnimatedAmountText(
                  amount: summary.monthlyExpense,
                  fontSize: 32.sp,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              if (summary.previousMonthExpense > 0)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color:
                        (isDecrease
                                ? AppColor.electricEmerald
                                : AppColor.expenseRed)
                            .withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isDecrease
                            ? Icons.trending_down_rounded
                            : Icons.trending_up_rounded,
                        size: 14.sp,
                        color: isDecrease
                            ? AppColor.electricEmerald
                            : AppColor.expenseRed,
                      ),
                      SizedBox(width: 4.w),
                      appTextView(
                        '${isDecrease ? '-' : '+'}$pctAbs%',
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: isDecrease
                            ? AppColor.electricEmerald
                            : AppColor.expenseRed,
                        tabularFigures: true,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: 16.h),
          // Animated spending progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(8.r),
            child: Container(
              height: 8.h,
              width: double.infinity,
              color: Colors.white.withValues(alpha: 0.12),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: ratio),
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 680),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: value,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: ratio > 0.9
                              ? [AppColor.warningAmber, AppColor.expenseRed]
                              : [
                                  AppColor.electricEmerald,
                                  AppColor.premiumBlue,
                                ],
                        ),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SizedBox(height: 8.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: appTextView(
                  hasBudget
                      ? '${(ratio * 100).toStringAsFixed(0)}% of ${CommonMethods.formatCurrency(summary.totalBudgetLimit, compact: true)} budget'
                      : '${(ratio * 100).toStringAsFixed(0)}% of monthly income',
                  fontSize: 11.sp,
                  color: Colors.white70,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: 8.w),
              Flexible(
                child: appTextView(
                  summary.previousMonthExpense > 0
                      ? 'vs ${CommonMethods.formatCurrency(summary.previousMonthExpense, compact: true)} last mo'
                      : 'Offline ledger',
                  fontSize: 11.sp,
                  color: Colors.white70,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
