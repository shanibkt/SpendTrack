import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_button.dart';
import 'app_text_view.dart';

class ErrorStateWidget extends StatelessWidget {
  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  const ErrorStateWidget({
    super.key,
    this.title = 'Something needs attention',
    required this.message,
    this.retryLabel = 'Try Again',
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 28.w, vertical: 24.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68.w,
              height: 68.w,
              decoration: BoxDecoration(
                color: AppColor.expenseTint(context),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                size: 32.sp,
                color: AppColor.expenseRed,
              ),
            ),
            SizedBox(height: 16.h),
            appTextView(
              title,
              fontSize: 16.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8.h),
            appTextView(
              message,
              fontSize: 13.sp,
              fontWeight: FontWeight.w400,
              color: AppColor.secondaryText(context),
              textAlign: TextAlign.center,
              height: 1.45,
            ),
            SizedBox(height: 18.h),
            appButton(
              onPressed: onRetry,
              label: retryLabel,
              icon: Icons.refresh_rounded,
              height: 46.h,
            ),
          ],
        ),
      ),
    );
  }
}
