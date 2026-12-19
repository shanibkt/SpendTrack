import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_button.dart';
import 'app_text_view.dart';

class EmptyStateWidget extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryAction;
  final Color? accentColor;

  const EmptyStateWidget({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondaryAction,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? AppColor.premiumBlue;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 28.w, vertical: 24.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72.w,
              height: 72.w,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32.sp, color: accent),
            ),
            SizedBox(height: 16.h),
            appTextView(
              title,
              fontSize: 16.5.sp,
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
              height: 1.5,
            ),
            if (actionLabel != null && onAction != null) ...[
              SizedBox(height: 20.h),
              appButton(onPressed: onAction, label: actionLabel, height: 46.h),
            ],
            if (secondaryLabel != null && onSecondaryAction != null) ...[
              SizedBox(height: 8.h),
              appButton(
                onPressed: onSecondaryAction,
                label: secondaryLabel,
                variant: AppButtonVariant.ghost,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
