import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../data/models/transaction/transaction_model.dart';
import '../../../../util/app_color.dart';
import '../../../../util/app_constants.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';

class TransactionFilterSheet extends StatefulWidget {
  final TransactionFilter currentFilter;
  final List<CategoryModel> categories;
  final List<String> accounts;

  const TransactionFilterSheet({
    super.key,
    required this.currentFilter,
    required this.categories,
    required this.accounts,
  });

  @override
  State<TransactionFilterSheet> createState() => _TransactionFilterSheetState();
}

class _TransactionFilterSheetState extends State<TransactionFilterSheet> {
  late String _categoryName;
  late String _accountMask;
  late String _detectionSource;
  late String _datePreset;
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    _categoryName = widget.currentFilter.categoryName;
    _accountMask = widget.currentFilter.accountMask;
    _detectionSource = widget.currentFilter.detectionSource;
    _datePreset = widget.currentFilter.datePreset;
    _startDate = widget.currentFilter.startDate;
    _endDate = widget.currentFilter.endDate;
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: _startDate != null && _endDate != null
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : null,
    );
    if (range != null) {
      setState(() {
        _datePreset = 'custom';
        _startDate = range.start;
        _endDate = range.end;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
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
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                appTextView(
                  'Filter Transactions',
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColor.primaryText(context),
                ),
                appButton(
                  onPressed: () {
                    setState(() {
                      _categoryName = 'All';
                      _accountMask = 'All';
                      _detectionSource = 'all';
                      final defaultFilter = TransactionFilter.thisMonth();
                      _datePreset = defaultFilter.datePreset;
                      _startDate = defaultFilter.startDate;
                      _endDate = defaultFilter.endDate;
                    });
                  },
                  label: 'Reset',
                  variant: AppButtonVariant.ghost,
                  height: 34.h,
                  foregroundColor: AppColor.premiumBlue,
                ),
              ],
            ),
            SizedBox(height: 16.h),

            // Date Range
            appTextView(
              'Date Range',
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 8.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: [
                ('this_month', 'This Month'),
                ('last_month', 'Last Month'),
                ('last_7_days', 'Last 7 Days'),
                ('last_30_days', 'Last 30 Days'),
                ('all', 'All'),
                ('custom', 'Custom'),
              ].map((entry) {
                final isSelected = _datePreset == entry.$1;
                return appButton(
                  onPressed: () {
                    if (entry.$1 == 'custom') {
                      setState(() => _datePreset = 'custom');
                      _pickDateRange();
                    } else {
                      final f = TransactionFilter.withPreset(entry.$1);
                      setState(() {
                        _datePreset = entry.$1;
                        _startDate = f.startDate;
                        _endDate = f.endDate;
                      });
                    }
                  },
                  label: entry.$2,
                  variant: AppButtonVariant.chip,
                  isSelected: isSelected,
                );
              }).toList(),
            ),
            if (_datePreset == 'custom') ...[
              SizedBox(height: 8.h),
              appButton(
                onPressed: _pickDateRange,
                variant: AppButtonVariant.container,
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
                child: Row(
                  children: [
                    Icon(
                      Icons.date_range_rounded,
                      size: 18.sp,
                      color: AppColor.premiumBlue,
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: appTextView(
                        (_startDate != null && _endDate != null)
                            ? '${CommonMethods.formatDate(_startDate!)} — ${CommonMethods.formatDate(_endDate!)}'
                            : 'Select custom date range',
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w500,
                        color: AppColor.primaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(height: 16.h),

            // Detection Source
            appTextView(
              'Transaction Source',
              fontSize: 13.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 8.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children:
                  [
                    ('all', 'All Sources'),
                    (AppConstants.sourceSms, 'Auto SMS'),
                    (AppConstants.sourceManual, 'Manual Entry'),
                  ].map((entry) {
                    return appButton(
                      onPressed: () =>
                          setState(() => _detectionSource = entry.$1),
                      label: entry.$2,
                      variant: AppButtonVariant.chip,
                      isSelected: _detectionSource == entry.$1,
                    );
                  }).toList(),
            ),
            SizedBox(height: 16.h),

            // Account Identification
            if (widget.accounts.isNotEmpty) ...[
              appTextView(
                'Bank / Account',
                fontSize: 13.sp,
                fontWeight: FontWeight.w600,
                color: AppColor.primaryText(context),
              ),
              SizedBox(height: 8.h),
              Wrap(
                spacing: 8.w,
                runSpacing: 8.h,
                children: ['All', ...widget.accounts].map((acc) {
                  return appButton(
                    onPressed: () => setState(() => _accountMask = acc),
                    label: acc,
                    variant: AppButtonVariant.chip,
                    isSelected: _accountMask == acc,
                  );
                }).toList(),
              ),
              SizedBox(height: 16.h),
            ],

            // Categories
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
              children: ['All', ...widget.categories.map((c) => c.name)].map((
                name,
              ) {
                return appButton(
                  onPressed: () => setState(() => _categoryName = name),
                  label: name,
                  variant: AppButtonVariant.chip,
                  isSelected: _categoryName == name,
                );
              }).toList(),
            ),
            SizedBox(height: 22.h),

            appButton(
              onPressed: () {
                Navigator.of(context).pop(
                  widget.currentFilter.copyWith(
                    categoryName: _categoryName,
                    accountMask: _accountMask,
                    detectionSource: _detectionSource,
                    datePreset: _datePreset,
                    startDate: _startDate,
                    endDate: _endDate,
                    clearDateRange: _datePreset == 'all',
                  ),
                );
              },
              label: 'Apply Filters',
              width: double.infinity,
            ),
          ],
        ),
      ),
    );
  }
}
