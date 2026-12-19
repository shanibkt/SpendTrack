import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/budget/budget_model.dart';
import '../../../../data/models/category/category_model.dart';
import '../../../../service/local_service/budget/budget_local_service.dart';
import '../../../../service/local_service/category/category_local_service.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../util/common_methods.dart';

part 'budgets_event.dart';
part 'budgets_state.dart';

class BudgetsBloc extends Bloc<BudgetsEvent, BudgetsState> {
  final BudgetLocalService _budgetService;
  final CategoryLocalService _categoryService;
  String activeMonthKey = CommonMethods.currentMonthKey();

  BudgetsBloc({
    BudgetLocalService? budgetService,
    CategoryLocalService? categoryService,
  }) : _budgetService = budgetService ?? BudgetLocalService(),
       _categoryService = categoryService ?? CategoryLocalService(),
       super(BudgetsInitial()) {
    on<FetchBudgets>((event, emit) async {
      activeMonthKey = event.monthKey;
      emit(BudgetsLoading());
      try {
        final overview = await _budgetService.fetchMonthlyBudgetOverview(
          monthKey: event.monthKey,
        );
        final categories = await _categoryService.fetchCategories();
        emit(BudgetsLoaded(overview: overview, categories: categories));
      } on LocalException catch (e) {
        emit(BudgetsError(e.message));
      } catch (_) {
        emit(const BudgetsError('Unable to load budgets'));
      }
    }, transformer: restartable());

    on<SaveBudgetItem>((event, emit) async {
      if (event.budget.limitAmount <= 0) {
        emit(const BudgetsError('Budget limit must be greater than ₹0'));
        return;
      }
      try {
        await _budgetService.saveBudget(event.budget);
        emit(const BudgetsActionSuccess('Budget saved'));
      } on LocalException catch (e) {
        emit(BudgetsError(e.message));
      } catch (_) {
        emit(const BudgetsError('Unable to save budget'));
      }
    });

    on<DeleteBudgetItem>((event, emit) async {
      try {
        await _budgetService.deleteBudget(event.id);
        emit(const BudgetsActionSuccess('Budget removed'));
      } on LocalException catch (e) {
        emit(BudgetsError(e.message));
      } catch (_) {
        emit(const BudgetsError('Unable to remove budget'));
      }
    });
  }
}
