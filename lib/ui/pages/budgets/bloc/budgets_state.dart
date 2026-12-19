part of 'budgets_bloc.dart';

abstract class BudgetsState extends Equatable {
  const BudgetsState();

  @override
  List<Object?> get props => [];
}

class BudgetsInitial extends BudgetsState {}

class BudgetsLoading extends BudgetsState {}

class BudgetsLoaded extends BudgetsState {
  final MonthlyBudgetOverview overview;
  final List<CategoryModel> categories;

  const BudgetsLoaded({required this.overview, required this.categories});

  @override
  List<Object?> get props => [overview, categories];
}

class BudgetsActionSuccess extends BudgetsState {
  final String message;

  const BudgetsActionSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

class BudgetsError extends BudgetsState {
  final String errorMessage;

  const BudgetsError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
