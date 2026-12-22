part of 'transactions_bloc.dart';

abstract class TransactionsEvent extends Equatable {
  const TransactionsEvent();

  @override
  List<Object?> get props => [];
}

class FetchTransactions extends TransactionsEvent {
  final TransactionFilter filter;
  final bool loadMore;

  const FetchTransactions({
    this.filter = const TransactionFilter(),
    this.loadMore = false,
  });

  @override
  List<Object?> get props => [filter, loadMore];
}

class DeleteTransactionItem extends TransactionsEvent {
  final String id;

  const DeleteTransactionItem(this.id);

  @override
  List<Object?> get props => [id];
}

class MarkTransactionAsTransfer extends TransactionsEvent {
  final TransactionModel transaction;

  const MarkTransactionAsTransfer(this.transaction);

  @override
  List<Object?> get props => [transaction];
}
