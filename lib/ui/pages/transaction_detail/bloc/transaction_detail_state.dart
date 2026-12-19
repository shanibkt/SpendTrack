part of 'transaction_detail_bloc.dart';

abstract class TransactionDetailState extends Equatable {
  const TransactionDetailState();

  @override
  List<Object?> get props => [];
}

class TransactionDetailInitial extends TransactionDetailState {}

class TransactionDetailLoading extends TransactionDetailState {}

class TransactionDetailLoaded extends TransactionDetailState {
  final TransactionModel transaction;
  final List<CategoryModel> categories;

  const TransactionDetailLoaded({
    required this.transaction,
    required this.categories,
  });

  @override
  List<Object?> get props => [transaction, categories];
}

class TransactionDetailActionSuccess extends TransactionDetailState {
  final String message;
  final bool deleted;

  const TransactionDetailActionSuccess(this.message, {this.deleted = false});

  @override
  List<Object?> get props => [message, deleted];
}

class TransactionDetailError extends TransactionDetailState {
  final String errorMessage;

  const TransactionDetailError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
