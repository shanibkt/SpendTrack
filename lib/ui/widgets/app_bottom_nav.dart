import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_text_view.dart';

class AppBottomNavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const AppBottomNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class AppBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const AppBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  static const List<AppBottomNavItem> items = [
    AppBottomNavItem(
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    AppBottomNavItem(
      label: 'Transactions',
      icon: Icons.receipt_long_outlined,
      activeIcon: Icons.receipt_long_rounded,
    ),
    AppBottomNavItem(
      label: 'Budgets',
      icon: Icons.pie_chart_outline_rounded,
      activeIcon: Icons.pie_chart_rounded,
    ),
    AppBottomNavItem(
      label: 'Insights',
      icon: Icons.insights_outlined,
      activeIcon: Icons.insights_rounded,
    ),
    AppBottomNavItem(
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = AppColor.isDark(context);
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final activeColor = isDark ? AppColor.electricEmerald : AppColor.emeraldDark;
    final pillColor = isDark
        ? AppColor.electricEmerald.withValues(alpha: 0.16)
        : AppColor.emeraldDark.withValues(alpha: 0.1);

    return Container(
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        border: Border(
          top: BorderSide(color: AppColor.divider(context), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColor.cardShadow(context),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 8.h),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final totalWidth = constraints.maxWidth;
              final itemWidth = totalWidth / items.length;
              final pillWidth = 58.w;
              final pillHeight = 38.h;
              final leftOffset =
                  (currentIndex * itemWidth) + (itemWidth - pillWidth) / 2;

              return SizedBox(
                height: 56.h,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Modern animated sliding pill indicator
                    AnimatedPositioned(
                      duration: disableAnim
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      curve: Curves.easeInOutCubic,
                      left: leftOffset,
                      top: 2.h,
                      child: Container(
                        width: pillWidth,
                        height: pillHeight,
                        decoration: BoxDecoration(
                          color: pillColor,
                          borderRadius: BorderRadius.circular(19.r),
                        ),
                      ),
                    ),
                    // Row of bottom navigation items
                    Row(
                      children: List.generate(items.length, (index) {
                        final item = items[index];
                        final isSelected = index == currentIndex;
                        return Expanded(
                          child: InkWell(
                            onTap: () => onTap(index),
                            borderRadius: BorderRadius.circular(16.r),
                            splashColor: activeColor.withValues(alpha: 0.1),
                            highlightColor: Colors.transparent,
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 4.h),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedScale(
                                    scale: isSelected ? 1.15 : 1.0,
                                    duration: disableAnim
                                        ? Duration.zero
                                        : const Duration(milliseconds: 200),
                                    curve: Curves.easeOutBack,
                                    child: Icon(
                                      isSelected ? item.activeIcon : item.icon,
                                      size: 22.sp,
                                      color: isSelected
                                          ? activeColor
                                          : AppColor.secondaryText(context),
                                    ),
                                  ),
                                  SizedBox(height: 3.h),
                                  AnimatedDefaultTextStyle(
                                    duration: disableAnim
                                        ? Duration.zero
                                        : const Duration(milliseconds: 200),
                                    style: TextStyle(
                                      fontSize: 10.sp,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? (isDark
                                                ? AppColor.electricEmerald
                                                : AppColor.midnightNavy)
                                          : AppColor.secondaryText(context),
                                    ),
                                    child: appTextView(
                                      item.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
