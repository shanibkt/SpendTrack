import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../util/app_color.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';
import '../../../widgets/tracking_status_pill.dart';

class HomeTrackingBanner extends StatelessWidget {
  final bool isActive;
  final int detectedCount;
  final DateTime? lastScanTime;
  final VoidCallback onTap;

  const HomeTrackingBanner({
    super.key,
    required this.isActive,
    required this.detectedCount,
    required this.lastScanTime,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return appButton(
      onPressed: onTap,
      variant: AppButtonVariant.container,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      borderRadius: 16.r,
      backgroundColor: AppColor.surface(context),
      child: Row(
        children: [
          Flexible(
            flex: 3,
            child: TrackingStatusPill(
              isActive: isActive,
              label: isActive ? 'Automatic tracking active' : 'Tracking paused',
            ),
          ),
          SizedBox(width: 8.w),
          Flexible(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: appTextView(
                '$detectedCount SMS • ${CommonMethods.formatTimeAgo(lastScanTime)}',
                fontSize: 11.sp,
                fontWeight: FontWeight.w500,
                color: AppColor.secondaryText(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          SizedBox(width: 4.w),
          Icon(
            Icons.chevron_right_rounded,
            size: 16.sp,
            color: AppColor.secondaryText(context),
          ),
        ],
      ),
    );
  }
}
