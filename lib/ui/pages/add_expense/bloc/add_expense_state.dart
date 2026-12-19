part of 'add_expense_bloc.dart';

abstract class AddExpenseState extends Equatable {
  const AddExpenseState();

  @override
  List<Object?> get props => [];
}

class AddExpenseInitial extends AddExpenseState {}

class AddExpenseLoading extends AddExpenseState {}

class AddExpenseReady extends AddExpenseState {
  final List<CategoryModel> categories;

  const AddExpenseReady(this.categories);

  @override
  List<Object?> get props => [categories];
}

class AddExpenseSaving extends AddExpenseState {}

class AddExpenseSuccess extends AddExpenseState {
  final String message;

  const AddExpenseSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

class AddExpenseError extends AddExpenseState {
  final String errorMessage;

  const AddExpenseError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
