import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_text_view.dart';

class TrackingStatusPill extends StatefulWidget {
  final bool isActive;
  final String label;

  const TrackingStatusPill({
    super.key,
    required this.isActive,
    required this.label,
  });

  @override
  State<TrackingStatusPill> createState() => _TrackingStatusPillState();
}

class _TrackingStatusPillState extends State<TrackingStatusPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final dotColor = widget.isActive
        ? AppColor.electricEmerald
        : AppColor.warningAmber;
    final bgColor = widget.isActive
        ? AppColor.mintTint(context)
        : AppColor.warningTint(context);
    final textColor = widget.isActive
        ? (AppColor.isDark(context)
              ? AppColor.electricEmerald
              : AppColor.emeraldDark)
        : AppColor.warningAmber;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.isActive && !disableAnim)
            AnimatedBuilder(
              animation: _controller,
              builder: (_, _) {
                final scale = 0.85 + (_controller.value * 0.35);
                return Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 7.w,
                    height: 7.w,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              },
            )
          else
            Container(
              width: 7.w,
              height: 7.w,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          SizedBox(width: 6.w),
          Flexible(
            child: appTextView(
              widget.label,
              fontSize: 11.sp,
              fontWeight: FontWeight.w600,
              color: textColor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
