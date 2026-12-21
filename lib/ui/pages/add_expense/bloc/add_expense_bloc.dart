import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../data/models/transaction/transaction_model.dart';
import '../../../../service/local_service/category/category_local_service.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../service/local_service/transaction/transaction_local_service.dart';

part 'add_expense_event.dart';
part 'add_expense_state.dart';

class AddExpenseBloc extends Bloc<AddExpenseEvent, AddExpenseState> {
  final TransactionLocalService _txService;
  final CategoryLocalService _categoryService;

  AddExpenseBloc({
    TransactionLocalService? txService,
    CategoryLocalService? categoryService,
  }) : _txService = txService ?? TransactionLocalService(),
       _categoryService = categoryService ?? CategoryLocalService(),
       super(AddExpenseInitial()) {
    on<LoadAddExpenseCategories>((event, emit) async {
      emit(AddExpenseLoading());
      try {
        final categories = await _categoryService.fetchCategories();
        emit(AddExpenseReady(categories));
      } on LocalException catch (e) {
        emit(AddExpenseError(e.message));
      } catch (_) {
        emit(const AddExpenseError('Unable to load categories'));
      }
    });

    on<SaveManualTransaction>((event, emit) async {
      if (event.transaction.amount <= 0) {
        emit(const AddExpenseError('Amount must be greater than ₹0'));
        return;
      }
      if (event.transaction.merchant.trim().isEmpty) {
        emit(const AddExpenseError('Enter a merchant or description'));
        return;
      }
      emit(AddExpenseSaving());
      try {
        await _txService.insertTransaction(event.transaction);
        emit(const AddExpenseSuccess('Transaction saved offline'));
      } on LocalException catch (e) {
        emit(AddExpenseError(e.message));
      } catch (_) {
        emit(const AddExpenseError('Unable to save transaction'));
      }
    });

    on<CreateNewCategory>((event, emit) async {
      try {
        await _categoryService.createCategory(event.category);
        final categories = await _categoryService.fetchCategories();
        emit(AddExpenseReady(categories));
      } on LocalException catch (e) {
        emit(AddExpenseError(e.message));
      } catch (_) {
        emit(const AddExpenseError('Unable to create category'));
      }
    });
  }
}
