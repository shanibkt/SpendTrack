import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_text_view.dart';

/// Explicit positive privacy badge confirming no internet / cloud connection is required.
class OfflinePrivacyBadge extends StatelessWidget {
  final String text;

  const OfflinePrivacyBadge({
    super.key,
    this.text = '100% Offline • No Internet Required',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColor.isDark(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: AppColor.mintTint(context),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: AppColor.electricEmerald.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.shield_rounded,
            size: 13.sp,
            color: isDark ? AppColor.electricEmerald : AppColor.emeraldDark,
          ),
          SizedBox(width: 6.w),
          Flexible(
            child: appTextView(
              text,
              fontSize: 11.sp,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColor.electricEmerald : AppColor.emeraldDark,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
