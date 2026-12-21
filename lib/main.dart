import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers/app_bloc_providers.dart';
import 'core/theme/app_theme.dart';
import 'ui/pages/main_shell/main_shell_page.dart';
import 'ui/pages/onboarding/onboarding_page.dart';
import 'util/app_constants.dart';
import 'util/app_route.dart';
import 'util/app_sp.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSp.init();
  SpendTrackApp.themeModeNotifier.value = AppSp.themeMode;
  runApp(SpendTrackApp(showOnboarding: !AppSp.isOnboardingDone));
}

class SpendTrackApp extends StatelessWidget {
  final bool showOnboarding;

  static final ValueNotifier<ThemeMode> themeModeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.system);

  const SpendTrackApp({super.key, this.showOnboarding = false});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: AppBlocProviders.providers,
      child: ScreenUtilInit(
        designSize: const Size(
          AppConstants.designWidth,
          AppConstants.designHeight,
        ),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (context, _) {
          return ValueListenableBuilder<ThemeMode>(
            valueListenable: themeModeNotifier,
            builder: (context, mode, _) {
              return MaterialApp(
                title: AppConstants.appName,
                debugShowCheckedModeBanner: false,
                themeMode: mode,
                theme: AppTheme.lightTheme(),
                darkTheme: AppTheme.darkTheme(),
                onGenerateRoute: AppRoute.onGenerateRoute,
                home: showOnboarding
                    ? const OnboardingPage()
                    : const MainShellPage(),
              );
            },
          );
        },
      ),
    );
  }
}
