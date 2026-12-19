import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/common_methods.dart';

class CategoryIconBadge extends StatelessWidget {
  final String iconKey;
  final String colorHex;
  final double size;
  final double iconSize;
  final double borderRadius;

  const CategoryIconBadge({
    super.key,
    required this.iconKey,
    required this.colorHex,
    this.size = 42,
    this.iconSize = 20,
    this.borderRadius = 13,
  });

  @override
  Widget build(BuildContext context) {
    final catColor = CommonMethods.colorFromHex(colorHex);
    return Container(
      width: size.w,
      height: size.w,
      decoration: BoxDecoration(
        color: catColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(borderRadius.r),
      ),
      child: Icon(
        CommonMethods.categoryIconFromKey(iconKey),
        size: iconSize.sp,
        color: catColor,
      ),
    );
  }
}
