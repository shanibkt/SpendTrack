part of 'categories_bloc.dart';

abstract class CategoriesState extends Equatable {
  const CategoriesState();

  @override
  List<Object?> get props => [];
}

class CategoriesInitial extends CategoriesState {}

class CategoriesLoading extends CategoriesState {}

class CategoriesLoaded extends CategoriesState {
  final List<CategorySpendSummary> items;

  const CategoriesLoaded(this.items);

  @override
  List<Object?> get props => [items];
}

class CategoriesActionSuccess extends CategoriesState {
  final String message;

  const CategoriesActionSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

class CategoriesError extends CategoriesState {
  final String errorMessage;

  const CategoriesError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
