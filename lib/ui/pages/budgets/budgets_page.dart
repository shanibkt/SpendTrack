import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/budget/budget_model.dart';
import '../../../data/models/category/category_model.dart';
import '../../../util/app_color.dart';
import '../../../util/common_methods.dart';
import '../../widgets/animated_amount_text.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/budget_progress_card.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/error_state_widget.dart';
import '../../widgets/loading_skeleton_widget.dart';
import 'bloc/budgets_bloc.dart';
import 'widgets/budget_sheets.dart';

class BudgetsPage extends StatefulWidget {
  const BudgetsPage({super.key});

  @override
  State<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends State<BudgetsPage> {
  String _monthKey = CommonMethods.currentMonthKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    context.read<BudgetsBloc>().add(FetchBudgets(monthKey: _monthKey));
  }

  Future<void> _openEditor(
    List<CategoryModel> categories, {
    BudgetProgressModel? existing,
  }) async {
    final result = await showModalBottomSheet<BudgetEditorResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BudgetEditorSheet(
        monthKey: _monthKey,
        categories: categories,
        existing: existing,
      ),
    );
    if (result == null || !mounted) return;
    if (result.deleteId != null) {
      context.read<BudgetsBloc>().add(DeleteBudgetItem(result.deleteId!));
    } else if (result.savedBudget != null) {
      context.read<BudgetsBloc>().add(SaveBudgetItem(result.savedBudget!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentMonth = CommonMethods.currentMonthKey();

    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocConsumer<BudgetsBloc, BudgetsState>(
          listener: (context, state) {
            if (state is BudgetsActionSuccess) {
              CommonMethods.showAppSnackBar(context, state.message);
              _load();
            } else if (state is BudgetsError) {
              CommonMethods.showAppSnackBar(
                context,
                state.errorMessage,
                isError: true,
              );
            }
          },
          builder: (context, state) {
            final categories = state is BudgetsLoaded
                ? state.categories
                : <CategoryModel>[];

            return Column(
              children: [
                AppHeader(
                  title: 'Budgets',
                  subtitle: CommonMethods.formatMonthYear(_monthKey),
                  actions: [
                    if (categories.isNotEmpty)
                      appButton(
                        onPressed: () => _openEditor(categories),
                        label: 'Create',
                        icon: Icons.add_rounded,
                        variant: AppButtonVariant.secondary,
                        height: 38.h,
                        padding: EdgeInsets.symmetric(horizontal: 12.w),
                        fontSize: 12.5.sp,
                      ),
                  ],
                ),
                Expanded(child: _buildBody(context, state, currentMonth)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    BudgetsState state,
    String currentMonth,
  ) {
    if (state is BudgetsLoading || state is BudgetsInitial) {
      return const LoadingSkeletonWidget(cardCount: 4);
    }

    if (state is BudgetsError) {
      return ErrorStateWidget(message: state.errorMessage, onRetry: _load);
    }

    if (state is! BudgetsLoaded) return const SizedBox.shrink();

    final overview = state.overview;
    final disableAnim = MediaQuery.disableAnimationsOf(context);

    if (overview.items.isEmpty) {
      return Column(
        children: [
          _MonthBar(
            monthKey: _monthKey,
            canGoNext: _monthKey != currentMonth,
            onPrev: () {
              setState(
                () => _monthKey = CommonMethods.previousMonthKey(_monthKey),
              );
              _load();
            },
            onNext: () {
              setState(() => _monthKey = CommonMethods.nextMonthKey(_monthKey));
              _load();
            },
          ),
          Expanded(
            child: EmptyStateWidget(
              icon: Icons.pie_chart_outline_rounded,
              title: 'No budget created',
              message:
                  'Set category spending limits for ${CommonMethods.formatMonthYear(_monthKey)} to receive real-time local alerts before overspending.',
              actionLabel: 'Create First Budget',
              onAction: () => _openEditor(state.categories),
            ),
          ),
        ],
      );
    }

    final remaining = overview.remainingAmount;
    final overAll = remaining < 0;

    return RefreshIndicator(
      color: AppColor.electricEmerald,
      onRefresh: () async => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 90.h),
        children: [
          _MonthBar(
            monthKey: _monthKey,
            canGoNext: _monthKey != currentMonth,
            onPrev: () {
              setState(
                () => _monthKey = CommonMethods.previousMonthKey(_monthKey),
              );
              _load();
            },
            onNext: () {
              setState(() => _monthKey = CommonMethods.nextMonthKey(_monthKey));
              _load();
            },
          ),
          SizedBox(height: 12.h),

          // Monthly Overview Card
          Container(
            padding: EdgeInsets.all(18.w),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColor.midnightNavy, Color(0xFF1A2947)],
              ),
              borderRadius: BorderRadius.circular(22.r),
              boxShadow: [
                BoxShadow(
                  color: AppColor.midnightNavy.withValues(alpha: 0.22),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                appTextView(
                  'Monthly Budget Overview',
                  fontSize: 12.5.sp,
                  color: Colors.white70,
                ),
                SizedBox(height: 6.h),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: AnimatedAmountText(
                        amount: overview.totalSpent,
                        fontSize: 28.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    appTextView(
                      'of ${CommonMethods.formatCurrency(overview.totalBudget)}',
                      fontSize: 12.5.sp,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70,
                      tabularFigures: true,
                    ),
                  ],
                ),
                SizedBox(height: 14.h),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8.r),
                  child: Container(
                    height: 8.h,
                    width: double.infinity,
                    color: Colors.white.withValues(alpha: 0.14),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(
                        begin: 0,
                        end: overview.overallRatio,
                      ),
                      duration: disableAnim
                          ? Duration.zero
                          : const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      builder: (_, value, _) {
                        return FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: value,
                          child: Container(
                            decoration: BoxDecoration(
                              color: overAll
                                  ? AppColor.expenseRed
                                  : AppColor.electricEmerald,
                              borderRadius: BorderRadius.circular(8.r),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                SizedBox(height: 10.h),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: appTextView(
                        overAll
                            ? 'Exceeded by ${CommonMethods.formatCurrency(remaining.abs())}'
                            : '${CommonMethods.formatCurrency(remaining)} remaining',
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: overAll
                            ? AppColor.expenseRed
                            : AppColor.electricEmerald,
                        tabularFigures: true,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(width: 8.w),
                    appTextView(
                      '${(overview.overallRatio * 100).toStringAsFixed(0)}% utilized',
                      fontSize: 11.5.sp,
                      color: Colors.white70,
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (overview.alertCount > 0) ...[
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
              decoration: BoxDecoration(
                color: AppColor.warningTint(context),
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(
                  color: AppColor.warningAmber.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.notifications_active_rounded,
                    color: AppColor.warningAmber,
                    size: 19.sp,
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: appTextView(
                      '${overview.alertCount} ${overview.alertCount == 1 ? 'category has' : 'categories have'} crossed your alert threshold.',
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColor.primaryText(context),
                    ),
                  ),
                ],
              ),
            ),
          ],

          SizedBox(height: 16.h),
          appTextView(
            'Category Budgets (${overview.items.length})',
            fontSize: 15.sp,
            fontWeight: FontWeight.w600,
            color: AppColor.primaryText(context),
          ),
          SizedBox(height: 10.h),

          ...overview.items.map(
            (item) => Padding(
              padding: EdgeInsets.only(bottom: 12.h),
              child: BudgetProgressCard(
                item: item,
                onTap: () => _openEditor(state.categories, existing: item),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthBar extends StatelessWidget {
  final String monthKey;
  final bool canGoNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  const _MonthBar({
    required this.monthKey,
    required this.canGoNext,
    required this.onPrev,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: AppColor.divider(context)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          appButton(
            onPressed: onPrev,
            variant: AppButtonVariant.ghost,
            width: 34.w,
            height: 34.w,
            padding: EdgeInsets.zero,
            child: Icon(
              Icons.chevron_left_rounded,
              color: AppColor.primaryText(context),
            ),
          ),
          appTextView(
            CommonMethods.formatMonthYear(monthKey),
            fontSize: 13.5.sp,
            fontWeight: FontWeight.w600,
            color: AppColor.primaryText(context),
          ),
          appButton(
            onPressed: canGoNext ? onNext : null,
            isDisabled: !canGoNext,
            variant: AppButtonVariant.ghost,
            width: 34.w,
            height: 34.w,
            padding: EdgeInsets.zero,
            child: Icon(
              Icons.chevron_right_rounded,
              color: canGoNext
                  ? AppColor.primaryText(context)
                  : AppColor.secondaryText(context),
            ),
          ),
        ],
      ),
    );
  }
}
