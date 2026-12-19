import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_button.dart';

class AppSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;
  final String hintText;
  final FocusNode? focusNode;

  const AppSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onClear,
    this.hintText = 'Search merchant, category, or notes...',
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46.h,
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColor.divider(context)),
      ),
      child: Row(
        children: [
          SizedBox(width: 14.w),
          Icon(
            Icons.search_rounded,
            size: 19.sp,
            color: AppColor.secondaryText(context),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w500,
                color: AppColor.primaryText(context),
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w400,
                  color: AppColor.secondaryText(context),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 10.h),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(right: 6.w),
              child: appButton(
                onPressed: () {
                  controller.clear();
                  onClear?.call();
                  onChanged('');
                },
                variant: AppButtonVariant.ghost,
                width: 32.w,
                height: 32.w,
                padding: EdgeInsets.zero,
                child: Icon(
                  Icons.close_rounded,
                  size: 17.sp,
                  color: AppColor.secondaryText(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
