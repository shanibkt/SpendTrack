import 'package:material_ui/material_ui.dart';

import '../ui/pages/add_expense/add_expense_page.dart';
import '../ui/pages/categories/categories_page.dart';
import '../ui/pages/main_shell/main_shell_page.dart';
import '../ui/pages/onboarding/onboarding_page.dart';
import '../ui/pages/sms_tracking/sms_tracking_page.dart';
import '../ui/pages/transaction_detail/transaction_detail_page.dart';
import '../util/app_constants.dart';

class AppRoute {
  AppRoute._();

  static const String onboarding = '/onboarding';
  static const String mainShell = '/main';
  static const String addExpense = '/add-expense';
  static const String transactionDetail = '/transaction-detail';
  static const String smsTracking = '/sms-tracking';
  static const String categories = '/categories';

  static Future<T?> push<T>(BuildContext context, Widget page) {
    return Navigator.of(context).push<T>(_smoothRoute<T>(page));
  }

  static Future<T?> pushAndClear<T>(BuildContext context, Widget page) {
    return Navigator.of(context)
        .pushAndRemoveUntil<T>(_smoothRoute<T>(page), (route) => false);
  }

  static PageRoute<T> _smoothRoute<T>(Widget page) {
    return PageRouteBuilder<T>(
      transitionDuration: AppConstants.pageDuration,
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) {
          return child;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.05, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case onboarding:
        return _smoothRoute(const OnboardingPage());
      case mainShell:
        return _smoothRoute(const MainShellPage());
      case addExpense:
        return _smoothRoute(const AddExpensePage());
      case smsTracking:
        return _smoothRoute(const SmsTrackingPage());
      case categories:
        return _smoothRoute(const CategoriesPage());
      case transactionDetail:
        final txId = settings.arguments is String ? settings.arguments as String : "";
        return _smoothRoute(TransactionDetailPage(transactionId: txId));
      default:
        return _smoothRoute(const MainShellPage());
    }
  }
}
