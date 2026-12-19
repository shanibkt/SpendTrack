import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'animated_amount_text.dart';
import 'app_text_view.dart';

class FinancialSummaryCard extends StatelessWidget {
  final String label;
  final double amount;
  final IconData icon;
  final Color accentColor;
  final Color iconBgColor;
  final String? subtitle;
  final bool compact;

  const FinancialSummaryCard({
    super.key,
    required this.label,
    required this.amount,
    required this.icon,
    required this.accentColor,
    required this.iconBgColor,
    this.subtitle,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: AppColor.divider(context)),
        boxShadow: [
          BoxShadow(
            color: AppColor.cardShadow(context),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32.w,
                height: 32.w,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(icon, size: 17.sp, color: accentColor),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: appTextView(
                  label,
                  fontSize: 12.sp,
                  fontWeight: FontWeight.w500,
                  color: AppColor.secondaryText(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          AnimatedAmountText(
            amount: amount,
            fontSize: 16.sp,
            fontWeight: FontWeight.w700,
            color: AppColor.primaryText(context),
            compact: compact,
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            SizedBox(height: 3.h),
            appTextView(
              subtitle!,
              fontSize: 10.sp,
              fontWeight: FontWeight.w500,
              color: accentColor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
