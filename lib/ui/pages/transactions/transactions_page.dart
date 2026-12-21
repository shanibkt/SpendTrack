import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/transaction/transaction_model.dart';
import '../../../util/app_color.dart';
import '../../../util/app_constants.dart';
import '../../../util/app_route.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_search_bar.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/error_state_widget.dart';
import '../../widgets/financial_summary_card.dart';
import '../../widgets/loading_skeleton_widget.dart';
import '../../widgets/transaction_card.dart';
import '../add_expense/add_expense_page.dart';
import '../transaction_detail/transaction_detail_page.dart';
import 'bloc/transactions_bloc.dart';
import 'widgets/transaction_filter_sheet.dart';

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key});

  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounce;

  TransactionFilter _filter = TransactionFilter.thisMonth();
  bool _showSearchBar = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _refreshList();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _refreshList() {
    final bloc = context.read<TransactionsBloc>();
    bloc.page = 1;
    bloc.isFetching = false;
    bloc.add(FetchTransactions(filter: _filter, loadMore: false));
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      final bloc = context.read<TransactionsBloc>();
      final state = bloc.state;
      if (state is TransactionsLoaded &&
          state.bundle.hasMore &&
          !bloc.isFetching) {
        bloc.add(FetchTransactions(filter: _filter, loadMore: true));
      }
    }
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      setState(() => _filter = _filter.copyWith(search: query));
      _refreshList();
    });
  }

  Future<void> _openFilterSheet(
    List<CategoryModel> categories,
    List<String> accounts,
  ) async {
    final updated = await showModalBottomSheet<TransactionFilter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TransactionFilterSheet(
        currentFilter: _filter,
        categories: categories,
        accounts: accounts,
      ),
    );
    if (updated != null) {
      setState(() => _filter = updated);
      _refreshList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocConsumer<TransactionsBloc, TransactionsState>(
          listener: (context, state) {
            if (state is TransactionsActionSuccess) {
              CommonMethods.showAppSnackBar(context, state.message);
              _refreshList();
            } else if (state is TransactionsError) {
              CommonMethods.showAppSnackBar(
                context,
                state.errorMessage,
                isError: true,
              );
            }
          },
          builder: (context, state) {
            final categories = state is TransactionsLoaded
                ? state.categories
                : (state is TransactionsEmpty
                      ? state.categories
                      : <CategoryModel>[]);
            final accounts = state is TransactionsLoaded
                ? state.bundle.availableAccounts
                : (state is TransactionsEmpty
                      ? state.availableAccounts
                      : <String>[]);

            return Column(
              children: [
                AppHeader(
                  title: 'Transactions',
                  subtitle: 'Offline SMS & manual ledger',
                  actions: [
                    appButton(
                      onPressed: () {
                        setState(() => _showSearchBar = !_showSearchBar);
                        if (_showSearchBar) {
                          Future.delayed(
                            const Duration(milliseconds: 80),
                            () => _searchFocusNode.requestFocus(),
                          );
                        } else if (_searchController.text.isNotEmpty) {
                          _searchController.clear();
                          _onSearchChanged('');
                        }
                      },
                      variant: AppButtonVariant.container,
                      width: 40.w,
                      height: 40.w,
                      padding: EdgeInsets.zero,
                      borderRadius: 12.r,
                      tooltip: 'Search transactions',
                      child: Icon(
                        _showSearchBar
                            ? Icons.search_off_rounded
                            : Icons.search_rounded,
                        size: 19.sp,
                        color: AppColor.primaryText(context),
                      ),
                    ),
                    SizedBox(width: 8.w),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        appButton(
                          onPressed: () =>
                              _openFilterSheet(categories, accounts),
                          variant: AppButtonVariant.container,
                          width: 40.w,
                          height: 40.w,
                          padding: EdgeInsets.zero,
                          borderRadius: 12.r,
                          tooltip: 'Filter transactions',
                          child: Icon(
                            Icons.tune_rounded,
                            size: 19.sp,
                            color: AppColor.primaryText(context),
                          ),
                        ),
                        if (_filter.hasAdvancedFilters)
                          Positioned(
                            top: -2,
                            right: -2,
                            child: Container(
                              width: 10.w,
                              height: 10.w,
                              decoration: const BoxDecoration(
                                color: AppColor.electricEmerald,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),

                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: _showSearchBar
                      ? Padding(
                          padding: EdgeInsets.fromLTRB(16.w, 2.h, 16.w, 10.h),
                          child: AppSearchBar(
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            onChanged: _onSearchChanged,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),

                // Type Filter Pills
                SizedBox(
                  height: 38.h,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    children:
                        [
                          ('all', 'All'),
                          (AppConstants.typeExpense, 'Expenses'),
                          (AppConstants.typeIncome, 'Income'),
                          (AppConstants.typeTransfer, 'Transfers'),
                          (AppConstants.typeRefund, 'Refunds'),
                        ].map((chip) {
                          return Padding(
                            padding: EdgeInsets.only(right: 8.w),
                            child: appButton(
                              onPressed: () {
                                setState(() {
                                  _filter = _filter.copyWith(type: chip.$1);
                                });
                                _refreshList();
                              },
                              label: chip.$2,
                              variant: AppButtonVariant.chip,
                              isSelected: _filter.type == chip.$1,
                            ),
                          );
                        }).toList(),
                  ),
                ),
                SizedBox(height: 10.h),

                Expanded(child: _buildBody(context, state)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, TransactionsState state) {
    if (state is TransactionsLoading || state is TransactionsInitial) {
      return const LoadingSkeletonWidget(cardCount: 5);
    }

    if (state is TransactionsError) {
      return ErrorStateWidget(
        message: state.errorMessage,
        onRetry: _refreshList,
      );
    }

    if (state is TransactionsEmpty) {
      final isSearching =
          _filter.search.trim().isNotEmpty ||
          _filter.hasAdvancedFilters ||
          _filter.type != 'all';
      return EmptyStateWidget(
        icon: isSearching
            ? Icons.search_off_rounded
            : Icons.receipt_long_outlined,
        title: isSearching ? 'No matching results' : 'No transactions found',
        message: isSearching
            ? 'Try clearing your search keyword or adjusting active category and date filters.'
            : 'Scan your bank SMS inbox or tap Add Expense to create your first entry.',
        actionLabel: isSearching ? 'Clear All Filters' : 'Add Expense',
        onAction: () async {
          if (isSearching) {
            _searchController.clear();
            setState(() => _filter = const TransactionFilter());
            _refreshList();
          } else {
            await AppRoute.push(context, const AddExpensePage());
            if (mounted) _refreshList();
          }
        },
      );
    }

    if (state is! TransactionsLoaded) {
      return const SizedBox.shrink();
    }

    final bundle = state.bundle;
    final catMap = {for (final c in state.categories) c.name: c};
    final grouped = _groupTransactions(bundle.transactions);

    return RefreshIndicator(
      color: AppColor.electricEmerald,
      onRefresh: () async => _refreshList(),
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 90.h),
        children: [
          // Summary Strip
          Row(
            children: [
              Expanded(
                child: FinancialSummaryCard(
                  label: 'Total Income',
                  amount: bundle.totalIncome,
                  icon: Icons.south_west_rounded,
                  accentColor: AppColor.incomeGreen,
                  iconBgColor: AppColor.mintTint(context),
                  compact: bundle.totalIncome >= 100000,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: FinancialSummaryCard(
                  label: 'Total Expenses',
                  amount: bundle.totalExpense,
                  icon: Icons.north_east_rounded,
                  accentColor: AppColor.expenseRed,
                  iconBgColor: AppColor.expenseTint(context),
                  compact: bundle.totalExpense >= 100000,
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),

          // Grouped List
          for (final group in grouped) ...[
            Padding(
              padding: EdgeInsets.only(bottom: 8.h, top: 6.h),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  appTextView(
                    group.label,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColor.secondaryText(context),
                  ),
                  appTextView(
                    '${group.items.length} items',
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w500,
                    color: AppColor.secondaryText(context),
                  ),
                ],
              ),
            ),
            for (final tx in group.items)
              Padding(
                padding: EdgeInsets.only(bottom: 10.h),
                child: TransactionCard(
                  transaction: tx,
                  categoryIconKey: catMap[tx.categoryName]?.iconKey ?? 'other',
                  categoryColorHex:
                      catMap[tx.categoryName]?.colorHex ?? '#8791A3',
                  enableSwipeActions: true,
                  onTap: () async {
                    if (tx.id == null) return;
                    await AppRoute.push(
                      context,
                      TransactionDetailPage(transactionId: tx.id!),
                    );
                    if (mounted) _refreshList();
                  },
                  onDelete: () async {
                    if (tx.id == null) return;
                    final confirmed = await CommonMethods.showConfirmDeleteDialog(
                      context,
                      title: 'Delete Transaction?',
                      message:
                          'Remove ${tx.categoryName} (${CommonMethods.formatCurrency(tx.amount)}) from your local ledger?',
                    );
                    if (!context.mounted) return;
                    if (confirmed) {
                      context.read<TransactionsBloc>().add(
                        DeleteTransactionItem(tx.id!),
                      );
                    }
                  },
                ),
              ),
          ],

          if (state.isLoadingMore)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16.h),
              child: const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColor.electricEmerald,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<_TxGroup> _groupTransactions(List<TransactionModel> list) {
    final map = <String, List<TransactionModel>>{};
    for (final tx in list) {
      final label = CommonMethods.formatRelativeDateLabel(tx.transactionDate);
      map.putIfAbsent(label, () => []).add(tx);
    }
    return map.entries
        .map((e) => _TxGroup(label: e.key, items: e.value))
        .toList();
  }
}

class _TxGroup {
  final String label;
  final List<TransactionModel> items;

  _TxGroup({required this.label, required this.items});
}
