import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_button.dart';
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
    final activeBg = isDark
        ? AppColor.electricEmerald.withValues(alpha: 0.16)
        : AppColor.softMint;
    final activeFg = isDark ? AppColor.electricEmerald : AppColor.emeraldDark;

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
          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 8.h),
          child: Row(
            children: List.generate(items.length, (index) {
              final item = items[index];
              final isSelected = index == currentIndex;
              return Expanded(
                child: appButton(
                  onPressed: () => onTap(index),
                  variant: AppButtonVariant.ghost,
                  padding: EdgeInsets.symmetric(vertical: 4.h, horizontal: 2.w),
                  height: null,
                  borderRadius: 16.r,
                  backgroundColor: Colors.transparent,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedContainer(
                        duration: disableAnim
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: EdgeInsets.symmetric(
                          horizontal: isSelected ? 14.w : 8.w,
                          vertical: 4.h,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected ? activeBg : Colors.transparent,
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                        child: AnimatedScale(
                          scale: isSelected ? 1.08 : 1.0,
                          duration: disableAnim
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          child: Icon(
                            isSelected ? item.activeIcon : item.icon,
                            size: 21.sp,
                            color: isSelected
                                ? activeFg
                                : AppColor.secondaryText(context),
                          ),
                        ),
                      ),
                      SizedBox(height: 3.h),
                      appTextView(
                        item.label,
                        fontSize: 10.sp,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: isSelected
                            ? (isDark
                                  ? AppColor.electricEmerald
                                  : AppColor.midnightNavy)
                            : AppColor.secondaryText(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
