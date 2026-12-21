import 'package:flutter_bloc/flutter_bloc.dart';

import '../../ui/pages/add_expense/bloc/add_expense_bloc.dart';
import '../../ui/pages/budgets/bloc/budgets_bloc.dart';
import '../../ui/pages/categories/bloc/categories_bloc.dart';
import '../../ui/pages/home/bloc/home_bloc.dart';
import '../../ui/pages/insights/bloc/insights_bloc.dart';
import '../../ui/pages/onboarding/bloc/onboarding_bloc.dart';
import '../../ui/pages/settings/bloc/settings_bloc.dart';
import '../../ui/pages/sms_tracking/bloc/sms_tracking_bloc.dart';
import '../../ui/pages/transaction_detail/bloc/transaction_detail_bloc.dart';
import '../../ui/pages/transactions/bloc/transactions_bloc.dart';

/// Central global BLoC registration for SpendTrack.
class AppBlocProviders {
  AppBlocProviders._();

  static List<BlocProvider> get providers => [
    // Onboarding
    BlocProvider<OnboardingBloc>(create: (_) => OnboardingBloc()),

    // Home Dashboard
    BlocProvider<HomeBloc>(create: (_) => HomeBloc()),

    // Transactions & Details
    BlocProvider<TransactionsBloc>(create: (_) => TransactionsBloc()),
    BlocProvider<TransactionDetailBloc>(create: (_) => TransactionDetailBloc()),
    BlocProvider<AddExpenseBloc>(create: (_) => AddExpenseBloc()),

    // Automatic SMS Tracking
    BlocProvider<SmsTrackingBloc>(create: (_) => SmsTrackingBloc()),

    // Categories & Budgets
    BlocProvider<CategoriesBloc>(create: (_) => CategoriesBloc()),
    BlocProvider<BudgetsBloc>(create: (_) => BudgetsBloc()),

    // Insights & Analytics
    BlocProvider<InsightsBloc>(create: (_) => InsightsBloc()),

    // Settings & Backup
    BlocProvider<SettingsBloc>(create: (_) => SettingsBloc()),
  ];
}
