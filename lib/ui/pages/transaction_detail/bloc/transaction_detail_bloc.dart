import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../data/models/transaction/transaction_model.dart';
import '../../../../service/local_service/category/category_local_service.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../service/local_service/transaction/transaction_local_service.dart';

part 'transaction_detail_event.dart';
part 'transaction_detail_state.dart';

class TransactionDetailBloc
    extends Bloc<TransactionDetailEvent, TransactionDetailState> {
  final TransactionLocalService _txService;
  final CategoryLocalService _categoryService;

  TransactionDetailBloc({
    TransactionLocalService? txService,
    CategoryLocalService? categoryService,
  }) : _txService = txService ?? TransactionLocalService(),
       _categoryService = categoryService ?? CategoryLocalService(),
       super(TransactionDetailInitial()) {
    on<FetchTransactionDetail>((event, emit) async {
      emit(TransactionDetailLoading());
      try {
        final tx = await _txService.fetchTransactionById(event.transactionId);
        if (tx == null) {
          emit(const TransactionDetailError('Transaction not found'));
          return;
        }
        final categories = await _categoryService.fetchCategories();
        emit(TransactionDetailLoaded(transaction: tx, categories: categories));
      } on LocalException catch (e) {
        emit(TransactionDetailError(e.message));
      } catch (_) {
        emit(const TransactionDetailError('Unable to load transaction'));
      }
    });

    on<UpdateTransactionDetail>((event, emit) async {
      try {
        await _txService.updateTransaction(event.updated);
        emit(const TransactionDetailActionSuccess('Transaction updated'));
      } on LocalException catch (e) {
        emit(TransactionDetailError(e.message));
      } catch (_) {
        emit(const TransactionDetailError('Unable to update transaction'));
      }
    });

    on<DeleteTransactionDetail>((event, emit) async {
      try {
        await _txService.deleteTransaction(event.transactionId);
        emit(
          const TransactionDetailActionSuccess(
            'Transaction deleted',
            deleted: true,
          ),
        );
      } on LocalException catch (e) {
        emit(TransactionDetailError(e.message));
      } catch (_) {
        emit(const TransactionDetailError('Unable to delete transaction'));
      }
    });

    on<ReportTransactionParseIssue>((event, emit) async {
      try {
        await _txService.reportParseIssue(
          transactionId: event.transactionId,
          issueType: event.issueType,
          comment: event.comment,
        );
        emit(
          const TransactionDetailActionSuccess(
            'Saved parse feedback locally to improve future detection',
          ),
        );
      } on LocalException catch (e) {
        emit(TransactionDetailError(e.message));
      } catch (_) {
        emit(const TransactionDetailError('Unable to save feedback'));
      }
    });
  }
}
