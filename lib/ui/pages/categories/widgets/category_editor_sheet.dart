import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../util/app_color.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';
import '../../../widgets/category_icon_badge.dart';

class CategoryEditorSheet extends StatefulWidget {
  final CategoryModel? existing;

  const CategoryEditorSheet({super.key, this.existing});

  @override
  State<CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends State<CategoryEditorSheet> {
  late final TextEditingController _nameCtrl;
  late String _iconKey;
  late String _colorHex;

  static const List<String> _iconKeys = [
    'food',
    'groceries',
    'shopping',
    'transport',
    'fuel',
    'bills',
    'entertainment',
    'healthcare',
    'education',
    'travel',
    'housing',
    'personal',
    'other',
  ];

  static const List<String> _colorPalette = [
    '#16C784',
    '#4C7DFF',
    '#F59E0B',
    '#8B5CF6',
    '#EC4899',
    '#EF4444',
    '#0EA5E9',
    '#14B8A6',
    '#EA580C',
    '#64748B',
  ];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _iconKey = widget.existing?.iconKey ?? 'food';
    _colorHex = widget.existing?.colorHex ?? '#16C784';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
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
            Row(
              children: [
                CategoryIconBadge(
                  iconKey: _iconKey,
                  colorHex: _colorHex,
                  size: 46,
                  iconSize: 22,
                ),
                SizedBox(width: 12.w),
                appTextView(
                  isEdit ? 'Edit Category' : 'New Custom Category',
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColor.primaryText(context),
                ),
              ],
            ),
            SizedBox(height: 16.h),
            TextField(
              controller: _nameCtrl,
              style: TextStyle(
                fontSize: 14.sp,
                color: AppColor.primaryText(context),
              ),
              decoration: InputDecoration(
                labelText: 'Category Name',
                hintText: 'e.g., Fitness, Pet Care, Subscriptions',
                filled: true,
                fillColor: AppColor.background(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
              ),
            ),
            SizedBox(height: 16.h),
            appTextView(
              'Select Icon',
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 8.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: _iconKeys.map((key) {
                final isSel = key == _iconKey;
                return appButton(
                  onPressed: () => setState(() => _iconKey = key),
                  variant: AppButtonVariant.container,
                  width: 46.w,
                  height: 46.w,
                  padding: EdgeInsets.zero,
                  borderRadius: 12.r,
                  borderColor: isSel
                      ? CommonMethods.colorFromHex(_colorHex)
                      : AppColor.divider(context),
                  backgroundColor: isSel
                      ? CommonMethods.colorFromHex(_colorHex)
                            .withValues(alpha: 0.14)
                      : AppColor.background(context),
                  child: Icon(
                    CommonMethods.categoryIconFromKey(key),
                    size: 20.sp,
                    color: isSel
                        ? CommonMethods.colorFromHex(_colorHex)
                        : AppColor.secondaryText(context),
                  ),
                );
              }).toList(),
            ),
            SizedBox(height: 16.h),
            appTextView(
              'Select Color',
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 8.h),
            Wrap(
              spacing: 10.w,
              runSpacing: 10.h,
              children: _colorPalette.map((hex) {
                final isSel = hex == _colorHex;
                final color = CommonMethods.colorFromHex(hex);
                return appButton(
                  onPressed: () => setState(() => _colorHex = hex),
                  variant: AppButtonVariant.container,
                  width: 34.w,
                  height: 34.w,
                  padding: EdgeInsets.zero,
                  borderRadius: 18.r,
                  backgroundColor: color,
                  borderColor: isSel ? AppColor.primaryText(context) : color,
                  child: isSel
                      ? Icon(
                          Icons.check_rounded,
                          size: 16.sp,
                          color: Colors.white,
                        )
                      : const SizedBox.shrink(),
                );
              }).toList(),
            ),
            SizedBox(height: 20.h),
            appButton(
              onPressed: () {
                final name = _nameCtrl.text.trim();
                if (name.isEmpty) {
                  CommonMethods.showAppSnackBar(
                    context,
                    'Please enter a category name',
                    isError: true,
                  );
                  return;
                }
                final model =
                    (widget.existing ??
                            CategoryModel(
                              name: name,
                              iconKey: _iconKey,
                              colorHex: _colorHex,
                              isDefault: false,
                              sortOrder: 99,
                              createdAt: DateTime.now(),
                            ))
                        .copyWith(
                          name: name,
                          iconKey: _iconKey,
                          colorHex: _colorHex,
                        );
                Navigator.of(context).pop(model);
              },
              label: isEdit ? 'Update Category' : 'Create Category',
              width: double.infinity,
            ),
          ],
        ),
      ),
    );
  }
}
