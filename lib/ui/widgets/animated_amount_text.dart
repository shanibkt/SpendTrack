import 'package:material_ui/material_ui.dart';

import '../../util/common_methods.dart';
import 'app_text_view.dart';

/// Smoothly animates financial values from 0 or previous value to target amount.
class AnimatedAmountText extends StatelessWidget {
  final double amount;
  final double fontSize;
  final FontWeight fontWeight;
  final Color color;
  final bool showPlusSign;
  final bool compact;
  final bool showDecimal;
  final Duration duration;

  static bool _hasAnimatedThisSession = false;

  const AnimatedAmountText({
    super.key,
    required this.amount,
    required this.fontSize,
    this.fontWeight = FontWeight.w700,
    required this.color,
    this.showPlusSign = false,
    this.compact = false,
    this.showDecimal = false,
    this.duration = const Duration(milliseconds: 650),
  });

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final shouldAnimate = !disableAnim && !_hasAnimatedThisSession && amount != 0;

    if (shouldAnimate) {
      _hasAnimatedThisSession = true;
    }

    if (!shouldAnimate) {
      return appTextView(
        CommonMethods.formatCurrency(
          amount,
          showPlusSign: showPlusSign,
          compact: compact,
          showDecimal: showDecimal,
        ),
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        tabularFigures: true,
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: amount),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        return appTextView(
          CommonMethods.formatCurrency(
            value,
            showPlusSign: showPlusSign,
            compact: compact,
            showDecimal: showDecimal,
          ),
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
          tabularFigures: true,
        );
      },
    );
  }
}
