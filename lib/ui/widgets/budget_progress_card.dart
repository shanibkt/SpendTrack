import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/budget/budget_model.dart';
import '../../util/app_color.dart';
import '../../util/common_methods.dart';
import 'app_button.dart';
import 'app_text_view.dart';
import 'category_icon_badge.dart';

class BudgetProgressCard extends StatelessWidget {
  final BudgetProgressModel item;
  final VoidCallback onTap;

  const BudgetProgressCard({
    super.key,
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final statusColor = item.isOverBudget
        ? AppColor.expenseRed
        : item.isNearLimit
        ? AppColor.warningAmber
        : AppColor.electricEmerald;

    final statusLabel = item.isOverBudget
        ? 'Exceeded'
        : item.isNearLimit
        ? 'Near Limit'
        : 'On Track';

    final statusBg = item.isOverBudget
        ? AppColor.expenseTint(context)
        : item.isNearLimit
        ? AppColor.warningTint(context)
        : AppColor.mintTint(context);

    final progress = item.utilizationRatio.clamp(0.0, 1.0);

    return appButton(
      onPressed: onTap,
      variant: AppButtonVariant.container,
      padding: EdgeInsets.all(15.w),
      borderRadius: 18.r,
      backgroundColor: AppColor.surface(context),
      boxShadow: [
        BoxShadow(
          color: AppColor.cardShadow(context),
          blurRadius: 12,
          offset: const Offset(0, 5),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CategoryIconBadge(
                iconKey: item.iconKey,
                colorHex: item.colorHex,
                size: 40,
                iconSize: 19,
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    appTextView(
                      item.budget.categoryName,
                      fontSize: 14.5.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColor.primaryText(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 2.h),
                    appTextView(
                      '${item.transactionCount} transactions this month',
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w400,
                      color: AppColor.secondaryText(context),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 4.h),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: appTextView(
                  statusLabel,
                  fontSize: 10.5.sp,
                  fontWeight: FontWeight.w600,
                  color: statusColor,
                ),
              ),
            ],
          ),
          SizedBox(height: 14.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(8.r),
            child: Container(
              height: 8.h,
              width: double.infinity,
              color: AppColor.elevatedSurface(context),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: progress),
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: value,
                    child: Container(
                      decoration: BoxDecoration(
                        color: statusColor,
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SizedBox(height: 10.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: appTextView(
                  '${CommonMethods.formatCurrency(item.spentAmount)} of ${CommonMethods.formatCurrency(item.budget.limitAmount)}',
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColor.primaryText(context),
                  tabularFigures: true,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: 8.w),
              Flexible(
                child: appTextView(
                  item.remainingAmount >= 0
                      ? '${CommonMethods.formatCurrency(item.remainingAmount)} left (${item.utilizationPercent.toStringAsFixed(0)}%)'
                      : '${CommonMethods.formatCurrency(item.remainingAmount.abs())} over',
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w600,
                  color: item.isOverBudget
                      ? AppColor.expenseRed
                      : AppColor.secondaryText(context),
                  tabularFigures: true,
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
