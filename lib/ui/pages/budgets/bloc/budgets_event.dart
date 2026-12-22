part of 'budgets_bloc.dart';

abstract class BudgetsEvent extends Equatable {
  const BudgetsEvent();

  @override
  List<Object?> get props => [];
}

class FetchBudgets extends BudgetsEvent {
  final String monthKey;

  const FetchBudgets({required this.monthKey});

  @override
  List<Object?> get props => [monthKey];
}

class SaveBudgetItem extends BudgetsEvent {
  final BudgetModel budget;

  const SaveBudgetItem(this.budget);

  @override
  List<Object?> get props => [budget];
}

class DeleteBudgetItem extends BudgetsEvent {
  final String id;

  const DeleteBudgetItem(this.id);

  @override
  List<Object?> get props => [id];
}
