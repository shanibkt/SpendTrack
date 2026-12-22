import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/budget/budget_model.dart';
import '../../../../data/models/category/category_model.dart';
import '../../../../util/app_color.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';
import '../../../widgets/category_icon_badge.dart';

class BudgetEditorSheet extends StatefulWidget {
  final String monthKey;
  final List<CategoryModel> categories;
  final BudgetProgressModel? existing;

  const BudgetEditorSheet({
    super.key,
    required this.monthKey,
    required this.categories,
    this.existing,
  });

  @override
  State<BudgetEditorSheet> createState() => _BudgetEditorSheetState();
}

class _BudgetEditorSheetState extends State<BudgetEditorSheet> {
  late final TextEditingController _limitCtrl;
  late String _selectedCategory;
  late double _alertThreshold;

  @override
  void initState() {
    super.initState();
    _limitCtrl = TextEditingController(
      text: widget.existing != null
          ? widget.existing!.budget.limitAmount.toStringAsFixed(0)
          : '',
    );
    _selectedCategory =
        widget.existing?.budget.categoryName ??
        (widget.categories.isNotEmpty
            ? widget.categories.first.name
            : 'Food & Dining');
    _alertThreshold = widget.existing?.budget.alertThreshold ?? 0.8;
  }

  @override
  void dispose() {
    _limitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;

    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h + bottomInset),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: AppColor.divider(context),
                  borderRadius: BorderRadius.circular(10.r),
                ),
              ),
            ),
            SizedBox(height: 16.h),
            appTextView(
              isEdit ? 'Edit Category Budget' : 'Create Monthly Budget',
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 4.h),
            appTextView(
              CommonMethods.formatMonthYear(widget.monthKey),
              fontSize: 12.sp,
              color: AppColor.secondaryText(context),
            ),
            SizedBox(height: 16.h),

            if (!isEdit) ...[
              appTextView(
                'Category',
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: AppColor.primaryText(context),
              ),
              SizedBox(height: 8.h),
              Wrap(
                spacing: 8.w,
                runSpacing: 8.h,
                children: widget.categories.map((cat) {
                  return appButton(
                    onPressed: () =>
                        setState(() => _selectedCategory = cat.name),
                    label: cat.name,
                    variant: AppButtonVariant.chip,
                    isSelected: _selectedCategory == cat.name,
                  );
                }).toList(),
              ),
              SizedBox(height: 16.h),
            ] else ...[
              Row(
                children: [
                  CategoryIconBadge(
                    iconKey: widget.existing!.iconKey,
                    colorHex: widget.existing!.colorHex,
                  ),
                  SizedBox(width: 12.w),
                  appTextView(
                    widget.existing!.budget.categoryName,
                    fontSize: 15.5.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColor.primaryText(context),
                  ),
                ],
              ),
              SizedBox(height: 16.h),
            ],

            TextField(
              controller: _limitCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: false,
              ),
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w700,
                color: AppColor.primaryText(context),
              ),
              decoration: InputDecoration(
                labelText: 'Monthly Limit (₹)',
                hintText: 'e.g., 5000',
                prefixText: '₹ ',
                filled: true,
                fillColor: AppColor.background(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
              ),
            ),
            SizedBox(height: 16.h),

            appTextView(
              'Alert Threshold',
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 8.h),
            Row(
              children: [0.7, 0.8, 0.9].map((threshold) {
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4.w),
                    child: appButton(
                      onPressed: () =>
                          setState(() => _alertThreshold = threshold),
                      label: '${(threshold * 100).toInt()}% Spent',
                      variant: AppButtonVariant.chip,
                      isSelected: (_alertThreshold - threshold).abs() < 0.02,
                    ),
                  ),
                );
              }).toList(),
            ),
            SizedBox(height: 20.h),

            Row(
              children: [
                if (isEdit && widget.existing!.budget.id != null) ...[
                  Expanded(
                    child: appButton(
                      onPressed: () => Navigator.of(context).pop(
                        BudgetEditorResult(
                          deleteId: widget.existing!.budget.id,
                        ),
                      ),
                      label: 'Delete',
                      variant: AppButtonVariant.danger,
                    ),
                  ),
                  SizedBox(width: 10.w),
                ],
                Expanded(
                  flex: 2,
                  child: appButton(
                    onPressed: () {
                      final amount = double.tryParse(_limitCtrl.text.trim());
                      if (amount == null || amount <= 0) {
                        CommonMethods.showAppSnackBar(
                          context,
                          'Enter a valid positive budget amount',
                          isError: true,
                        );
                        return;
                      }
                      final matchedCat = widget.categories.firstWhere(
                        (c) => c.name == _selectedCategory,
                        orElse: () => widget.categories.last,
                      );
                      final model =
                          (widget.existing?.budget ??
                                  BudgetModel(
                                    categoryId: matchedCat.id,
                                    categoryName: matchedCat.name,
                                    limitAmount: amount,
                                    monthKey: widget.monthKey,
                                    alertThreshold: _alertThreshold,
                                    createdAt: DateTime.now(),
                                  ))
                              .copyWith(
                                limitAmount: amount,
                                alertThreshold: _alertThreshold,
                              );
                      Navigator.of(context)
                          .pop(BudgetEditorResult(savedBudget: model));
                    },
                    label: isEdit ? 'Update Budget' : 'Save Budget',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class BudgetEditorResult {
  final BudgetModel? savedBudget;
  final String? deleteId;

  const BudgetEditorResult({this.savedBudget, this.deleteId});
}
