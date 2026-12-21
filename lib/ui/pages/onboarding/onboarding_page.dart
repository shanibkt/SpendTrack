import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../util/app_color.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_route.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_view.dart';
import '../main_shell/main_shell_page.dart';
import 'bloc/onboarding_bloc.dart';
import 'widgets/onboarding_slides.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pageController = PageController();
  late final AppLifecycleListener _lifecycleListener;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (_currentPage == 3 && mounted) {
          context.read<OnboardingBloc>().add(
            const RecheckOnboardingSmsPermission(),
          );
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    setState(() => _currentPage = index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OnboardingBloc, OnboardingState>(
      listener: (context, state) {
        if (state is OnboardingScanning && _currentPage != 4) {
          _goToPage(4);
        } else if (state is OnboardingScanCompleted && _currentPage != 4) {
          _goToPage(4);
        } else if (state is OnboardingCompleted) {
          AppRoute.pushAndClear(context, const MainShellPage());
        }
      },
      builder: (context, state) {
        return Scaffold(
          backgroundColor: AppColor.background(context),
          body: SafeArea(
            child: Column(
              children: [
                // Top bar: Brand + Step dots + Skip
                Padding(
                  padding: EdgeInsets.fromLTRB(20.w, 12.h, 16.w, 8.h),
                  child: Row(
                    children: [
                      const SpendTrackBrandMark(),
                      const Spacer(),
                      Row(
                        children: List.generate(5, (i) {
                          final active = i == _currentPage;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            margin: EdgeInsets.symmetric(horizontal: 3.w),
                            width: active ? 22.w : 7.w,
                            height: 7.h,
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColor.electricEmerald
                                  : AppColor.divider(context),
                              borderRadius: BorderRadius.circular(10.r),
                            ),
                          );
                        }),
                      ),
                      const Spacer(),
                      if (_currentPage < 3)
                        appButton(
                          onPressed: () => _goToPage(3),
                          label: 'Skip',
                          variant: AppButtonVariant.ghost,
                          height: 34.h,
                          padding: EdgeInsets.symmetric(horizontal: 10.w),
                          fontSize: 12.5.sp,
                        )
                      else
                        SizedBox(width: 54.w),
                    ],
                  ),
                ),

                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: _currentPage == 4
                        ? const NeverScrollableScrollPhysics()
                        : const BouncingScrollPhysics(),
                    onPageChanged: (index) =>
                        setState(() => _currentPage = index),
                    children: [
                      OnboardingWelcomeSlide(onNext: () => _goToPage(1)),
                      OnboardingPrivacySlide(onNext: () => _goToPage(2)),
                      OnboardingAutoTrackingSlide(onNext: () => _goToPage(3)),
                      OnboardingPermissionSlide(
                        state: state,
                        onRequestAccess: () {
                          context.read<OnboardingBloc>().add(
                            const RequestSmsAccessAndScan(),
                          );
                        },
                        onSkipManual: () {
                          context.read<OnboardingBloc>().add(
                            const SkipSmsPermissionAndContinue(),
                          );
                        },
                        onOpenSettings: () {
                          context.read<OnboardingBloc>().add(
                            const OpenSmsPermissionSettings(),
                          );
                        },
                      ),
                      OnboardingScanSlide(
                        state: state,
                        onRetryScan: () {
                          context.read<OnboardingBloc>().add(
                            const StartInitialSmsScan(),
                          );
                        },
                        onFinish: () {
                          context.read<OnboardingBloc>().add(
                            const CompleteOnboarding(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class SpendTrackBrandMark extends StatelessWidget {
  const SpendTrackBrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(11.r),
          child: Image.asset(
            AppConstants.appLogoPath,
            width: 32.w,
            height: 32.w,
            fit: BoxFit.cover,
          ),
        ),
        SizedBox(width: 7.w),
        appTextView(
          'SpendTrack',
          fontSize: 16.sp,
          fontWeight: FontWeight.w700,
          color: AppColor.primaryText(context),
        ),
      ],
    );
  }
}
