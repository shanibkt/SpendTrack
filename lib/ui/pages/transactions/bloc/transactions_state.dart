part of 'transactions_bloc.dart';

abstract class TransactionsState extends Equatable {
  const TransactionsState();

  @override
  List<Object?> get props => [];
}

class TransactionsInitial extends TransactionsState {}

class TransactionsLoading extends TransactionsState {}

class TransactionsLoaded extends TransactionsState {
  final TransactionListBundle bundle;
  final List<CategoryModel> categories;
  final bool isLoadingMore;

  const TransactionsLoaded({
    required this.bundle,
    required this.categories,
    this.isLoadingMore = false,
  });

  @override
  List<Object?> get props => [bundle, categories, isLoadingMore];
}

class TransactionsEmpty extends TransactionsState {
  final TransactionFilter filter;
  final List<CategoryModel> categories;
  final List<String> availableAccounts;

  const TransactionsEmpty({
    required this.filter,
    required this.categories,
    required this.availableAccounts,
  });

  @override
  List<Object?> get props => [filter, categories, availableAccounts];
}

class TransactionsActionSuccess extends TransactionsState {
  final String message;

  const TransactionsActionSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

class TransactionsError extends TransactionsState {
  final String errorMessage;

  const TransactionsError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
