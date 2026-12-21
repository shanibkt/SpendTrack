import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/transaction/transaction_model.dart';
import '../../util/app_color.dart';
import '../../util/app_constants.dart';
import '../../util/common_methods.dart';
import 'app_button.dart';
import 'app_text_view.dart';
import 'category_icon_badge.dart';

class TransactionCard extends StatelessWidget {
  final TransactionModel transaction;
  final String categoryIconKey;
  final String categoryColorHex;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onMarkTransfer;
  final bool enableSwipeActions;

  const TransactionCard({
    super.key,
    required this.transaction,
    required this.categoryIconKey,
    required this.categoryColorHex,
    required this.onTap,
    this.onDelete,
    this.onMarkTransfer,
    this.enableSwipeActions = false,
  });

  @override
  Widget build(BuildContext context) {
    final isExpense = transaction.type == AppConstants.typeExpense;
    final isIncome =
        transaction.type == AppConstants.typeIncome ||
        transaction.type == AppConstants.typeRefund;
    final isTransfer = transaction.type == AppConstants.typeTransfer;

    final amountColor = isIncome
        ? AppColor.incomeGreen
        : isTransfer
        ? AppColor.transferPurple
        : AppColor.expenseRed;

    final prefix = isIncome ? '+' : (isExpense ? '-' : '');
    final formattedAmount =
        '$prefix${CommonMethods.formatCurrency(transaction.amount)}';

    final cardContent = appButton(
      onPressed: onTap,
      variant: AppButtonVariant.container,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      borderRadius: 16.r,
      backgroundColor: AppColor.surface(context),
      boxShadow: [
        BoxShadow(
          color: AppColor.cardShadow(context),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ],
      child: Row(
        children: [
          CategoryIconBadge(
            iconKey: isTransfer ? 'transfer' : categoryIconKey,
            colorHex: isTransfer ? '#8B5CF6' : categoryColorHex,
            size: 42,
            iconSize: 20,
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: appTextView(
                        transaction.categoryName,
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                        color: AppColor.primaryText(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (transaction.isAutoDetected) ...[
                      SizedBox(width: 6.w),
                      Tooltip(
                        message: 'Auto-detected from SMS',
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: AppColor.mintTint(context),
                            borderRadius: BorderRadius.circular(6.r),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.auto_awesome_rounded,
                                size: 10.sp,
                                color: AppColor.isDark(context)
                                    ? AppColor.electricEmerald
                                    : AppColor.emeraldDark,
                              ),
                              SizedBox(width: 3.w),
                              appTextView(
                                'SMS',
                                fontSize: 9.5.sp,
                                fontWeight: FontWeight.w600,
                                color: AppColor.isDark(context)
                                    ? AppColor.electricEmerald
                                    : AppColor.emeraldDark,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: 4.h),
                Row(
                  children: [
                    appTextView(
                      CommonMethods.formatTime(transaction.transactionDate),
                      fontSize: 11.5.sp,
                      fontWeight: FontWeight.w500,
                      color: AppColor.secondaryText(context),
                    ),
                    if (transaction.accountMask != null &&
                        transaction.accountMask!.isNotEmpty) ...[
                      appTextView(
                        ' • ${transaction.accountMask!}',
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColor.secondaryText(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (transaction.notes != null &&
                        transaction.notes!.isNotEmpty) ...[
                      Flexible(
                        child: appTextView(
                          ' • ${transaction.notes!}',
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w500,
                          color: AppColor.secondaryText(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: 10.w),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              appTextView(
                formattedAmount,
                fontSize: 14.5.sp,
                fontWeight: FontWeight.w700,
                color: amountColor,
                tabularFigures: true,
              ),
              SizedBox(height: 3.h),
              appTextView(
                transaction.paymentMethod,
                fontSize: 10.sp,
                fontWeight: FontWeight.w500,
                color: AppColor.secondaryText(context),
              ),
            ],
          ),
        ],
      ),
    );

    if (!enableSwipeActions || onDelete == null) {
      return cardContent;
    }

    return Dismissible(
      key: ValueKey('tx_dismiss_${transaction.id ?? transaction.hashCode}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        onDelete?.call();
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: EdgeInsets.only(right: 20.w),
        decoration: BoxDecoration(
          color: AppColor.expenseRed,
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.delete_outline_rounded,
              color: Colors.white,
              size: 20.sp,
            ),
            SizedBox(width: 6.w),
            appTextView(
              'Delete',
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ],
        ),
      ),
      child: cardContent,
    );
  }
}
