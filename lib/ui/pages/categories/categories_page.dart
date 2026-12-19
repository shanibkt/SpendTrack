import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/category/category_model.dart';
import '../../../util/app_color.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/category_icon_badge.dart';
import '../../widgets/error_state_widget.dart';
import '../../widgets/loading_skeleton_widget.dart';
import 'bloc/categories_bloc.dart';
import 'widgets/category_editor_sheet.dart';

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  final String _monthKey = CommonMethods.currentMonthKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    context.read<CategoriesBloc>().add(FetchCategories(monthKey: _monthKey));
  }

  Future<void> _openEditor([CategoryModel? existing]) async {
    final res = await showModalBottomSheet<CategoryModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CategoryEditorSheet(existing: existing),
    );
    if (res == null || !mounted) return;
    if (existing == null) {
      context.read<CategoriesBloc>().add(CreateCategory(res));
    } else {
      context.read<CategoriesBloc>().add(
        UpdateCategoryItem(updated: res, previousName: existing.name),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocConsumer<CategoriesBloc, CategoriesState>(
          listener: (context, state) {
            if (state is CategoriesActionSuccess) {
              CommonMethods.showAppSnackBar(context, state.message);
              _load();
            } else if (state is CategoriesError) {
              CommonMethods.showAppSnackBar(
                context,
                state.errorMessage,
                isError: true,
              );
            }
          },
          builder: (context, state) {
            return Column(
              children: [
                AppHeader(
                  title: 'Categories',
                  subtitle: CommonMethods.formatMonthYear(_monthKey),
                  showBack: true,
                  actions: [
                    appButton(
                      onPressed: () => _openEditor(),
                      label: 'Add',
                      icon: Icons.add_rounded,
                      variant: AppButtonVariant.secondary,
                      height: 38.h,
                      padding: EdgeInsets.symmetric(horizontal: 12.w),
                      fontSize: 12.5.sp,
                    ),
                  ],
                ),
                Expanded(child: _buildBody(context, state)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, CategoriesState state) {
    if (state is CategoriesLoading || state is CategoriesInitial) {
      return const LoadingSkeletonWidget(cardCount: 5);
    }
    if (state is CategoriesError) {
      return ErrorStateWidget(message: state.errorMessage, onRetry: _load);
    }
    if (state is! CategoriesLoaded) return const SizedBox.shrink();

    final items = state.items;
    return ListView.separated(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 24.h),
      itemCount: items.length,
      separatorBuilder: (_, _) => SizedBox(height: 10.h),
      itemBuilder: (_, i) {
        final summary = items[i];
        final cat = summary.category;
        final color = CommonMethods.colorFromHex(cat.colorHex);
        final ratio = (summary.percentage / 100).clamp(0.0, 1.0);

        return appButton(
          onPressed: () => _openEditor(cat),
          variant: AppButtonVariant.container,
          padding: EdgeInsets.all(14.w),
          borderRadius: 18.r,
          backgroundColor: AppColor.surface(context),
          child: Column(
            children: [
              Row(
                children: [
                  CategoryIconBadge(
                    iconKey: cat.iconKey,
                    colorHex: cat.colorHex,
                    size: 42,
                    iconSize: 20,
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: appTextView(
                                cat.name,
                                fontSize: 14.5.sp,
                                fontWeight: FontWeight.w600,
                                color: AppColor.primaryText(context),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!cat.isDefault) ...[
                              SizedBox(width: 6.w),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 6.w,
                                  vertical: 2.h,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColor.blueTint(context),
                                  borderRadius: BorderRadius.circular(6.r),
                                ),
                                child: appTextView(
                                  'Custom',
                                  fontSize: 9.5.sp,
                                  fontWeight: FontWeight.w600,
                                  color: AppColor.premiumBlue,
                                ),
                              ),
                            ],
                          ],
                        ),
                        SizedBox(height: 2.h),
                        appTextView(
                          '${summary.transactionCount} transactions • ${summary.percentage.toStringAsFixed(1)}% of spend',
                          fontSize: 11.5.sp,
                          color: AppColor.secondaryText(context),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      appTextView(
                        CommonMethods.formatCurrency(summary.spentAmount),
                        fontSize: 14.5.sp,
                        fontWeight: FontWeight.w700,
                        color: AppColor.primaryText(context),
                        tabularFigures: true,
                      ),
                      if (!cat.isDefault)
                        appButton(
                          onPressed: () async {
                            final confirmed =
                                await CommonMethods.showConfirmDeleteDialog(
                                  context,
                                  title: 'Delete "${cat.name}"?',
                                  message: 'Existing transactions in this category will move to Other.',
                                );
                            if (confirmed && context.mounted) {
                              context.read<CategoriesBloc>().add(
                                DeleteCategoryItem(cat),
                              );
                            }
                          },
                          label: 'Remove',
                          variant: AppButtonVariant.ghost,
                          height: 24.h,
                          padding: EdgeInsets.symmetric(horizontal: 4.w),
                          fontSize: 11.sp,
                          foregroundColor: AppColor.expenseRed,
                        ),
                    ],
                  ),
                ],
              ),
              SizedBox(height: 10.h),
              ClipRRect(
                borderRadius: BorderRadius.circular(6.r),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 5.h,
                  backgroundColor: AppColor.elevatedSurface(context),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
