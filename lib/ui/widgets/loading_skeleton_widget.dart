import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';

class LoadingSkeletonWidget extends StatefulWidget {
  final int cardCount;

  const LoadingSkeletonWidget({super.key, this.cardCount = 4});

  @override
  State<LoadingSkeletonWidget> createState() => _LoadingSkeletonWidgetState();
}

class _LoadingSkeletonWidgetState extends State<LoadingSkeletonWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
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

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final alpha = disableAnim ? 0.55 : (0.38 + _controller.value * 0.35);
        final boneColor = AppColor.divider(context).withValues(alpha: alpha);
        return ListView.separated(
          padding: EdgeInsets.all(16.w),
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: widget.cardCount,
          separatorBuilder: (_, _) => SizedBox(height: 12.h),
          itemBuilder: (_, index) {
            final height = index == 0 ? 132.h : 74.h;
            return Container(
              height: height,
              padding: EdgeInsets.all(16.w),
              decoration: BoxDecoration(
                color: AppColor.surface(context),
                borderRadius: BorderRadius.circular(18.r),
                border: Border.all(color: AppColor.divider(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: index == 0 ? 140.w : 180.w,
                    height: 12.h,
                    decoration: BoxDecoration(
                      color: boneColor,
                      borderRadius: BorderRadius.circular(6.r),
                    ),
                  ),
                  SizedBox(height: 10.h),
                  Container(
                    width: index == 0 ? 210.w : 120.w,
                    height: 16.h,
                    decoration: BoxDecoration(
                      color: boneColor,
                      borderRadius: BorderRadius.circular(6.r),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
