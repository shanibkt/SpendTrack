part of 'transaction_detail_bloc.dart';

abstract class TransactionDetailEvent extends Equatable {
  const TransactionDetailEvent();

  @override
  List<Object?> get props => [];
}

class FetchTransactionDetail extends TransactionDetailEvent {
  final String transactionId;

  const FetchTransactionDetail(this.transactionId);

  @override
  List<Object?> get props => [transactionId];
}

class UpdateTransactionDetail extends TransactionDetailEvent {
  final TransactionModel updated;

  const UpdateTransactionDetail(this.updated);

  @override
  List<Object?> get props => [updated];
}

class DeleteTransactionDetail extends TransactionDetailEvent {
  final String transactionId;

  const DeleteTransactionDetail(this.transactionId);

  @override
  List<Object?> get props => [transactionId];
}
