import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_button.dart';
import 'app_text_view.dart';

class PermissionExplanationCard extends StatelessWidget {
  final String title;
  final String description;
  final List<String> assurances;
  final String primaryLabel;
  final VoidCallback onPrimaryTap;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryTap;
  final bool isLoading;

  const PermissionExplanationCard({
    super.key,
    required this.title,
    required this.description,
    required this.assurances,
    required this.primaryLabel,
    required this.onPrimaryTap,
    this.secondaryLabel,
    this.onSecondaryTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(18.w),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(22.r),
        border: Border.all(color: AppColor.divider(context)),
        boxShadow: [
          BoxShadow(
            color: AppColor.cardShadow(context),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44.w,
                height: 44.w,
                decoration: BoxDecoration(
                  color: AppColor.mintTint(context),
                  borderRadius: BorderRadius.circular(14.r),
                ),
                child: Icon(
                  Icons.sms_outlined,
                  color: AppColor.isDark(context)
                      ? AppColor.electricEmerald
                      : AppColor.emeraldDark,
                  size: 22.sp,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: appTextView(
                  title,
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColor.primaryText(context),
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          appTextView(
            description,
            fontSize: 13.sp,
            fontWeight: FontWeight.w400,
            color: AppColor.secondaryText(context),
            height: 1.5,
          ),
          SizedBox(height: 14.h),
          ...assurances.map(
            (item) => Padding(
              padding: EdgeInsets.only(bottom: 8.h),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_rounded,
                    size: 16.sp,
                    color: AppColor.electricEmerald,
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: appTextView(
                      item,
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w500,
                      color: AppColor.primaryText(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 12.h),
          appButton(
            onPressed: onPrimaryTap,
            label: primaryLabel,
            isLoading: isLoading,
            width: double.infinity,
            icon: Icons.lock_open_rounded,
          ),
          if (secondaryLabel != null && onSecondaryTap != null) ...[
            SizedBox(height: 8.h),
            appButton(
              onPressed: onSecondaryTap,
              label: secondaryLabel,
              variant: AppButtonVariant.ghost,
              width: double.infinity,
            ),
          ],
        ],
      ),
    );
  }
}
