import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../util/app_color.dart';
import '../../../widgets/app_text_view.dart';

/// Screen 1 Visual: Sleek layered fintech summary card preview with subtle pulse.
class WelcomeHeroIllustration extends StatefulWidget {
  const WelcomeHeroIllustration({super.key});

  @override
  State<WelcomeHeroIllustration> createState() =>
      _WelcomeHeroIllustrationState();
}

class _WelcomeHeroIllustrationState extends State<WelcomeHeroIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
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
        final floatOffset = disableAnim ? 0.0 : (_controller.value - 0.5) * 8.h;
        return SizedBox(
          height: 248.h,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle ambient glow
              Container(
                width: 240.w,
                height: 180.h,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColor.electricEmerald.withValues(alpha: 0.18),
                      AppColor.premiumBlue.withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              // Back accent card
              Transform.translate(
                offset: Offset(16.w, -20.h + floatOffset * 0.5),
                child: Transform.rotate(
                  angle: 0.06,
                  child: Container(
                    width: 250.w,
                    height: 138.h,
                    decoration: BoxDecoration(
                      color: AppColor.premiumBlue.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(24.r),
                      border: Border.all(
                        color: AppColor.premiumBlue.withValues(alpha: 0.25),
                      ),
                    ),
                  ),
                ),
              ),
              // Main Midnight Navy Card
              Transform.translate(
                offset: Offset(0, floatOffset),
                child: Container(
                  width: 274.w,
                  padding: EdgeInsets.all(20.w),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColor.midnightNavy, Color(0xFF1B2B4B)],
                    ),
                    borderRadius: BorderRadius.circular(24.r),
                    boxShadow: [
                      BoxShadow(
                        color: AppColor.midnightNavy.withValues(alpha: 0.28),
                        blurRadius: 26,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: appTextView(
                              'Monthly Expenses',
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w500,
                              color: Colors.white70,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8.w,
                              vertical: 3.h,
                            ),
                            decoration: BoxDecoration(
                              color: AppColor.electricEmerald.withValues(
                                alpha: 0.18,
                              ),
                              borderRadius: BorderRadius.circular(20.r),
                            ),
                            child: appTextView(
                              'Offline Active',
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w600,
                              color: AppColor.electricEmerald,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 10.h),
                      appTextView(
                        '₹48,294',
                        fontSize: 28.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        tabularFigures: true,
                      ),
                      SizedBox(height: 14.h),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8.r),
                        child: LinearProgressIndicator(
                          value: 0.68,
                          minHeight: 7.h,
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColor.electricEmerald,
                          ),
                        ),
                      ),
                      SizedBox(height: 10.h),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: appTextView(
                              '18 bank SMS parsed',
                              fontSize: 11.sp,
                              color: Colors.white70,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          SizedBox(width: 8.w),
                          appTextView(
                            '100% On-Device',
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w600,
                            color: AppColor.electricEmerald,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Screen 2 Visual: Geometric privacy vault shield.
class OfflinePrivacyIllustration extends StatelessWidget {
  const OfflinePrivacyIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 196.h,
      alignment: Alignment.center,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 170.w,
            height: 170.w,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColor.mintTint(context),
            ),
          ),
          Container(
            width: 122.w,
            height: 122.w,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColor.surface(context),
              border: Border.all(
                color: AppColor.electricEmerald.withValues(alpha: 0.35),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColor.electricEmerald.withValues(alpha: 0.16),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Icon(
              Icons.verified_user_rounded,
              size: 52.sp,
              color: AppColor.electricEmerald,
            ),
          ),
          Positioned(
            top: 22.h,
            right: 76.w,
            child: _FloatingBadge(
              icon: Icons.cloud_off_rounded,
              color: AppColor.premiumBlue,
            ),
          ),
          Positioned(
            bottom: 24.h,
            left: 76.w,
            child: _FloatingBadge(
              icon: Icons.phonelink_lock_rounded,
              color: AppColor.midnightNavy,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingBadge extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _FloatingBadge({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40.w,
      height: 40.w,
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: AppColor.divider(context)),
        boxShadow: [
          BoxShadow(
            color: AppColor.cardShadow(context),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, size: 19.sp, color: color),
    );
  }
}

/// Screen 3 Visual: Bank SMS -> Categorized Expense Card transformation.
class SmsToExpenseIllustration extends StatelessWidget {
  const SmsToExpenseIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            color: AppColor.surface(context),
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: AppColor.divider(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.sms_rounded,
                    size: 14.sp,
                    color: AppColor.premiumBlue,
                  ),
                  SizedBox(width: 6.w),
                  appTextView(
                    'AD-HDFCBK • Bank Alert',
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColor.premiumBlue,
                  ),
                ],
              ),
              SizedBox(height: 6.h),
              appTextView(
                '"INR 845.00 debited from HDFC A/c XX4821 via UPI to Swiggy Instamart. Ref 4351890214."',
                fontSize: 11.5.sp,
                color: AppColor.secondaryText(context),
                height: 1.4,
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 8.h),
          child: Container(
            width: 34.w,
            height: 34.w,
            decoration: BoxDecoration(
              color: AppColor.mintTint(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.arrow_downward_rounded,
              size: 18.sp,
              color: AppColor.electricEmerald,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            color: AppColor.surface(context),
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(
              color: AppColor.electricEmerald.withValues(alpha: 0.45),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColor.electricEmerald.withValues(alpha: 0.12),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 40.w,
                height: 40.w,
                decoration: BoxDecoration(
                  color: AppColor.mintTint(context),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  Icons.shopping_basket_rounded,
                  size: 20.sp,
                  color: AppColor.electricEmerald,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    appTextView(
                      'Swiggy Instamart',
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColor.primaryText(context),
                    ),
                    SizedBox(height: 2.h),
                    appTextView(
                      'Groceries • HDFC ••4821',
                      fontSize: 11.sp,
                      color: AppColor.secondaryText(context),
                    ),
                  ],
                ),
              ),
              appTextView(
                '-₹845',
                fontSize: 15.sp,
                fontWeight: FontWeight.w700,
                color: AppColor.expenseRed,
                tabularFigures: true,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
