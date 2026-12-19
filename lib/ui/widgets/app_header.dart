import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_button.dart';
import 'app_text_view.dart';

class AppHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool showBack;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final Widget? leading;

  const AppHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = false,
    this.onBack,
    this.actions = const [],
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 10.h, 16.w, 8.h),
      child: Row(
        children: [
          if (showBack) ...[
            appButton(
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              variant: AppButtonVariant.container,
              width: 40.w,
              height: 40.w,
              padding: EdgeInsets.zero,
              borderRadius: 12.r,
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 17.sp,
                color: AppColor.primaryText(context),
              ),
            ),
            SizedBox(width: 12.w),
          ] else if (leading != null) ...[
            leading!,
            SizedBox(width: 12.w),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                appTextView(
                  title,
                  fontSize: 20.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColor.primaryText(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  SizedBox(height: 2.h),
                  appTextView(
                    subtitle!,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w400,
                    color: AppColor.secondaryText(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Row(mainAxisSize: MainAxisSize.min, children: actions),
        ],
      ),
    );
  }
}
