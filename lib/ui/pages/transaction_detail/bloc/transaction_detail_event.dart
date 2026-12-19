part of 'transaction_detail_bloc.dart';

abstract class TransactionDetailEvent extends Equatable {
  const TransactionDetailEvent();

  @override
  List<Object?> get props => [];
}

class FetchTransactionDetail extends TransactionDetailEvent {
  final int transactionId;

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
  final int transactionId;

  const DeleteTransactionDetail(this.transactionId);

  @override
  List<Object?> get props => [transactionId];
}

class ReportTransactionParseIssue extends TransactionDetailEvent {
  final int transactionId;
  final String issueType;
  final String? comment;

  const ReportTransactionParseIssue({
    required this.transactionId,
    required this.issueType,
    this.comment,
  });

  @override
  List<Object?> get props => [transactionId, issueType, comment];
}
