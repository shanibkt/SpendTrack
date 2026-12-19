import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../data/models/transaction/transaction_model.dart';
import '../../../../service/local_service/category/category_local_service.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../service/local_service/transaction/transaction_local_service.dart';
import '../../../../util/app_constants.dart';

part 'transactions_event.dart';
part 'transactions_state.dart';

class TransactionsBloc extends Bloc<TransactionsEvent, TransactionsState> {
  final TransactionLocalService _txService;
  final CategoryLocalService _categoryService;

  int page = 1;
  bool isFetching = false;
  TransactionFilter activeFilter = const TransactionFilter();
  final List<TransactionModel> _accumulated = [];

  TransactionsBloc({
    TransactionLocalService? txService,
    CategoryLocalService? categoryService,
  }) : _txService = txService ?? TransactionLocalService(),
       _categoryService = categoryService ?? CategoryLocalService(),
       super(TransactionsInitial()) {
    on<FetchTransactions>((event, emit) async {
      if (event.loadMore && isFetching) return;
      isFetching = true;
      activeFilter = event.filter;

      if (!event.loadMore) {
        page = 1;
        _accumulated.clear();
        emit(TransactionsLoading());
      } else if (state is TransactionsLoaded) {
        final prev = state as TransactionsLoaded;
        emit(
          TransactionsLoaded(
            bundle: prev.bundle,
            categories: prev.categories,
            isLoadingMore: true,
          ),
        );
      }

      try {
        final bundle = await _txService.fetchTransactions(
          filter: event.filter,
          page: page,
        );
        final categories = await _categoryService.fetchCategories();

        if (!event.loadMore) {
          _accumulated.clear();
        }
        _accumulated.addAll(bundle.transactions);
        page++;

        final mergedBundle = TransactionListBundle(
          transactions: List<TransactionModel>.unmodifiable(_accumulated),
          totalIncome: bundle.totalIncome,
          totalExpense: bundle.totalExpense,
          availableAccounts: bundle.availableAccounts,
          hasMore: bundle.hasMore,
        );

        if (mergedBundle.transactions.isEmpty) {
          emit(
            TransactionsEmpty(
              filter: event.filter,
              categories: categories,
              availableAccounts: bundle.availableAccounts,
            ),
          );
        } else {
          emit(
            TransactionsLoaded(
              bundle: mergedBundle,
              categories: categories,
              isLoadingMore: false,
            ),
          );
        }
      } on LocalException catch (e) {
        emit(TransactionsError(e.message));
      } catch (_) {
        emit(const TransactionsError('Something went wrong'));
      } finally {
        isFetching = false;
      }
    }, transformer: restartable());

    on<DeleteTransactionItem>((event, emit) async {
      try {
        await _txService.deleteTransaction(event.id);
        emit(const TransactionsActionSuccess('Transaction deleted'));
      } on LocalException catch (e) {
        emit(TransactionsError(e.message));
      } catch (_) {
        emit(const TransactionsError('Unable to delete transaction'));
      }
    });

    on<MarkTransactionAsTransfer>((event, emit) async {
      try {
        await _txService.updateTransaction(
          event.transaction.copyWith(type: AppConstants.typeTransfer),
        );
        emit(const TransactionsActionSuccess('Marked as transfer'));
      } on LocalException catch (e) {
        emit(TransactionsError(e.message));
      } catch (_) {
        emit(const TransactionsError('Unable to update transaction'));
      }
    });
  }
}
