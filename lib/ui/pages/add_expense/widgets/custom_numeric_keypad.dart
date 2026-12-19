import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../util/app_color.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';

/// Calculator-style numeric keypad with basic +/- evaluation support for INR entry.
class CustomNumericKeypad extends StatelessWidget {
  final ValueChanged<String> onKeyTap;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final VoidCallback onEvaluate;

  const CustomNumericKeypad({
    super.key,
    required this.onKeyTap,
    required this.onBackspace,
    required this.onClear,
    required this.onEvaluate,
  });

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3', '+'],
      ['4', '5', '6', '-'],
      ['7', '8', '9', 'C'],
      ['.', '0', '00', '⌫'],
    ];

    return Container(
      padding: EdgeInsets.all(10.w),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(22.r),
        border: Border.all(color: AppColor.divider(context)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: rows.map((row) {
          return Padding(
            padding: EdgeInsets.only(bottom: row == rows.last ? 0 : 8.h),
            child: Row(
              children: row.map((key) {
                final isOperator = key == '+' || key == '-';
                final isAction = key == 'C' || key == '⌫';
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4.w),
                    child: appButton(
                      onPressed: () {
                        if (key == '⌫') {
                          onBackspace();
                        } else if (key == 'C') {
                          onClear();
                        } else {
                          onKeyTap(key);
                        }
                      },
                      variant: AppButtonVariant.container,
                      height: 48.h,
                      borderRadius: 14.r,
                      backgroundColor: isOperator
                          ? AppColor.blueTint(context)
                          : isAction
                          ? AppColor.elevatedSurface(context)
                          : AppColor.background(context),
                      borderColor: Colors.transparent,
                      child: key == '⌫'
                          ? Icon(
                              Icons.backspace_outlined,
                              size: 18.sp,
                              color: AppColor.primaryText(context),
                            )
                          : appTextView(
                              key,
                              fontSize: isOperator ? 20.sp : 18.sp,
                              fontWeight: FontWeight.w600,
                              color: isOperator
                                  ? AppColor.premiumBlue
                                  : isAction
                                  ? AppColor.expenseRed
                                  : AppColor.primaryText(context),
                              tabularFigures: true,
                            ),
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        }).toList(),
      ),
    );
  }
}
