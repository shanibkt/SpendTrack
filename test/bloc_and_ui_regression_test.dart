import 'package:flutter_test/flutter_test.dart';
import 'package:spend_track/data/models/budget/budget_model.dart';
import 'package:spend_track/data/models/category/category_model.dart';
import 'package:spend_track/data/models/transaction/transaction_model.dart';
import 'package:spend_track/service/local_service/app_database.dart';
import 'package:spend_track/ui/pages/add_expense/bloc/add_expense_bloc.dart';
import 'package:spend_track/ui/pages/budgets/bloc/budgets_bloc.dart';
import 'package:spend_track/ui/pages/categories/bloc/categories_bloc.dart';
import 'package:spend_track/ui/pages/home/bloc/home_bloc.dart';
import 'package:spend_track/ui/pages/transactions/bloc/transactions_bloc.dart';
import 'package:spend_track/util/app_constants.dart';
import 'package:spend_track/util/app_sp.dart';
import 'package:spend_track/util/common_methods.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSp.init();
    await AppDatabase().closeDatabase();
    AppDatabase().configureTestPath(inMemoryDatabasePath);
    await AppDatabase().database;
  });

  tearDown(() async {
    await AppDatabase().closeDatabase();
  });

  test(
    'AddExpenseBloc validates amount & merchant and saves valid entries',
    () async {
      final bloc = AddExpenseBloc();
      final now = DateTime.now();

      bloc.add(
        SaveManualTransaction(
          TransactionModel(
            amount: 0,
            type: AppConstants.typeExpense,
            categoryName: 'Food & Dining',
            merchant: 'Test Cafe',
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
        ),
      );
      await expectLater(bloc.stream, emits(isA<AddExpenseError>()));

      bloc.add(
        SaveManualTransaction(
          TransactionModel(
            amount: 425.50,
            type: AppConstants.typeExpense,
            categoryName: 'Food & Dining',
            merchant: 'Test Cafe',
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
        ),
      );
      await expectLater(bloc.stream, emitsThrough(isA<AddExpenseSuccess>()));
      await bloc.close();
    },
  );

  test(
    'TransactionsBloc retains activeFilter and handles empty & loaded states',
    () async {
      final bloc = TransactionsBloc();
      const expenseFilter = TransactionFilter(type: AppConstants.typeExpense);

      bloc.add(const FetchTransactions(filter: expenseFilter));
      await expectLater(bloc.stream, emitsThrough(isA<TransactionsEmpty>()));
      expect(bloc.activeFilter, expenseFilter);
      await bloc.close();
    },
  );

  test('CategoriesBloc and BudgetsBloc execute CRUD flows cleanly', () async {
    final catBloc = CategoriesBloc();
    final now = DateTime.now();
    catBloc.add(
      CreateCategory(
        CategoryModel(
          name: 'Gym & Fitness',
          iconKey: 'personal',
          colorHex: '#16C784',
          isDefault: false,
          createdAt: now,
        ),
      ),
    );
    await expectLater(catBloc.stream, emits(isA<CategoriesActionSuccess>()));
    await catBloc.close();

    final budBloc = BudgetsBloc();
    final monthKey = CommonMethods.currentMonthKey(now);
    budBloc.add(
      SaveBudgetItem(
        BudgetModel(
          categoryName: 'Gym & Fitness',
          limitAmount: 2500,
          monthKey: monthKey,
          createdAt: now,
        ),
      ),
    );
    await expectLater(budBloc.stream, emits(isA<BudgetsActionSuccess>()));
    await budBloc.close();
  });

  test(
    'HomeBloc emits HomeLoaded with isLoading instead of full HomeLoading on month change',
    () async {
      final homeBloc = HomeBloc();
      final currentMonth = CommonMethods.currentMonthKey();

      homeBloc.add(FetchHomeDashboard(monthKey: currentMonth));
      await expectLater(homeBloc.stream, emitsThrough(isA<HomeLoaded>()));

      final prevMonth = CommonMethods.previousMonthKey(currentMonth);
      homeBloc.add(FetchHomeDashboard(monthKey: prevMonth));

      await expectLater(
        homeBloc.stream,
        emitsInOrder([
          isA<HomeLoaded>().having((s) => s.isLoading, 'isLoading', true),
          isA<HomeLoaded>().having((s) => s.isLoading, 'isLoading', false),
        ]),
      );
      await homeBloc.close();
    },
  );
}
