part of 'add_expense_bloc.dart';

abstract class AddExpenseEvent extends Equatable {
  const AddExpenseEvent();

  @override
  List<Object?> get props => [];
}

class LoadAddExpenseCategories extends AddExpenseEvent {
  const LoadAddExpenseCategories();
}

class SaveManualTransaction extends AddExpenseEvent {
  final TransactionModel transaction;

  const SaveManualTransaction(this.transaction);

  @override
  List<Object?> get props => [transaction];
}

class CreateNewCategory extends AddExpenseEvent {
  final CategoryModel category;

  const CreateNewCategory(this.category);

  @override
  List<Object?> get props => [category];
}

