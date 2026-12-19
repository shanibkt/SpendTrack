import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../data/models/transaction/transaction_model.dart';
import '../../../../util/app_color.dart';
import '../../../../util/app_constants.dart';
import '../../../../util/common_methods.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_text_view.dart';
import '../../../widgets/category_icon_badge.dart';

class CategoryPickerSheet extends StatelessWidget {
  final List<CategoryModel> categories;
  final String currentCategory;

  const CategoryPickerSheet({
    super.key,
    required this.categories,
    required this.currentCategory,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 24.h),
      decoration: BoxDecoration(
        color: AppColor.surface(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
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
            'Choose Category',
            fontSize: 18.sp,
            fontWeight: FontWeight.w700,
            color: AppColor.primaryText(context),
          ),
          SizedBox(height: 14.h),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: 380.h),
            child: GridView.builder(
              shrinkWrap: true,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10.h,
                crossAxisSpacing: 10.w,
                childAspectRatio: 1.05,
              ),
              itemCount: categories.length,
              itemBuilder: (_, i) {
                final cat = categories[i];
                final isSelected = cat.name == currentCategory;
                final accent = CommonMethods.colorFromHex(cat.colorHex);
                return appButton(
                  onPressed: () => Navigator.of(context).pop(cat),
                  variant: AppButtonVariant.container,
                  borderColor: isSelected ? accent : AppColor.divider(context),
                  backgroundColor: isSelected
                      ? accent.withValues(alpha: 0.1)
                      : AppColor.background(context),
                  padding: EdgeInsets.all(8.w),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CategoryIconBadge(
                        iconKey: cat.iconKey,
                        colorHex: cat.colorHex,
                        size: 36,
                        iconSize: 18,
                      ),
                      SizedBox(height: 6.h),
                      appTextView(
                        cat.name,
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: AppColor.primaryText(context),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class EditTransactionSheet extends StatefulWidget {
  final TransactionModel transaction;
  final List<CategoryModel> categories;

  const EditTransactionSheet({
    super.key,
    required this.transaction,
    required this.categories,
  });

  @override
  State<EditTransactionSheet> createState() => _EditTransactionSheetState();
}

class _EditTransactionSheetState extends State<EditTransactionSheet> {
  late final TextEditingController _merchantCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _notesCtrl;
  late String _type;
  late String _categoryName;
  late String _paymentMethod;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _merchantCtrl = TextEditingController(text: widget.transaction.merchant);
    _amountCtrl = TextEditingController(
      text: widget.transaction.amount.toStringAsFixed(
        widget.transaction.amount % 1 == 0 ? 0 : 2,
      ),
    );
    _notesCtrl = TextEditingController(text: widget.transaction.notes ?? '');
    _type = widget.transaction.type;
    _categoryName = widget.transaction.categoryName;
    _paymentMethod = widget.transaction.paymentMethod;
    _date = widget.transaction.transactionDate;
  }

  @override
  void dispose() {
    _merchantCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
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
              'Edit Transaction',
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 14.h),
            _labeledField('Merchant / Payee', _merchantCtrl),
            SizedBox(height: 12.h),
            _labeledField(
              'Amount (₹)',
              _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            SizedBox(height: 12.h),
            appTextView(
              'Transaction Type',
              fontSize: 12.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.secondaryText(context),
            ),
            SizedBox(height: 6.h),
            Wrap(
              spacing: 8.w,
              children:
                  [
                    (AppConstants.typeExpense, 'Expense'),
                    (AppConstants.typeIncome, 'Income'),
                    (AppConstants.typeTransfer, 'Transfer'),
                    (AppConstants.typeRefund, 'Refund'),
                  ].map((t) {
                    return appButton(
                      onPressed: () => setState(() => _type = t.$1),
                      label: t.$2,
                      variant: AppButtonVariant.chip,
                      isSelected: _type == t.$1,
                    );
                  }).toList(),
            ),
            SizedBox(height: 12.h),
            appTextView(
              'Date',
              fontSize: 12.sp,
              fontWeight: FontWeight.w600,
              color: AppColor.secondaryText(context),
            ),
            SizedBox(height: 6.h),
            appButton(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (picked != null) {
                  setState(() {
                    _date = DateTime(
                      picked.year,
                      picked.month,
                      picked.day,
                      _date.hour,
                      _date.minute,
                    );
                  });
                }
              },
              variant: AppButtonVariant.container,
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 16.sp,
                    color: AppColor.premiumBlue,
                  ),
                  SizedBox(width: 10.w),
                  appTextView(
                    CommonMethods.formatDate(_date),
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w500,
                    color: AppColor.primaryText(context),
                  ),
                ],
              ),
            ),
            SizedBox(height: 12.h),
            _labeledField('Notes (Optional)', _notesCtrl, maxLines: 2),
            SizedBox(height: 18.h),
            appButton(
              onPressed: () {
                final parsedAmt = double.tryParse(_amountCtrl.text.trim());
                if (parsedAmt == null ||
                    parsedAmt <= 0 ||
                    _merchantCtrl.text.trim().isEmpty) {
                  CommonMethods.showAppSnackBar(
                    context,
                    'Enter a valid merchant name and positive amount',
                    isError: true,
                  );
                  return;
                }
                final cat = widget.categories.firstWhere(
                  (c) => c.name == _categoryName,
                  orElse: () => widget.categories.last,
                );
                Navigator.of(context).pop(
                  widget.transaction.copyWith(
                    merchant: _merchantCtrl.text.trim(),
                    amount: parsedAmt,
                    type: _type,
                    categoryId: cat.id,
                    categoryName: cat.name,
                    paymentMethod: _paymentMethod,
                    transactionDate: _date,
                    notes: _notesCtrl.text.trim().isEmpty
                        ? null
                        : _notesCtrl.text.trim(),
                  ),
                );
              },
              label: 'Save Changes',
              width: double.infinity,
            ),
          ],
        ),
      ),
    );
  }

  Widget _labeledField(
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        appTextView(
          label,
          fontSize: 12.sp,
          fontWeight: FontWeight.w600,
          color: AppColor.secondaryText(context),
        ),
        SizedBox(height: 6.h),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: TextStyle(
            fontSize: 13.5.sp,
            fontWeight: FontWeight.w500,
            color: AppColor.primaryText(context),
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppColor.background(context),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14.r),
              borderSide: BorderSide(color: AppColor.divider(context)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14.r),
              borderSide: BorderSide(color: AppColor.divider(context)),
            ),
            contentPadding: EdgeInsets.symmetric(
              horizontal: 14.w,
              vertical: 12.h,
            ),
          ),
        ),
      ],
    );
  }
}

class ReportParseIssueSheet extends StatefulWidget {
  const ReportParseIssueSheet({super.key});

  @override
  State<ReportParseIssueSheet> createState() => _ReportParseIssueSheetState();
}

class _ReportParseIssueSheetState extends State<ReportParseIssueSheet> {
  String _selectedIssue = 'Wrong merchant name';
  final TextEditingController _commentCtrl = TextEditingController();

  final List<String> _issues = const [
    'Wrong merchant name',
    'Wrong amount extracted',
    'Wrong transaction type (debit/credit)',
    'Wrong category assigned',
    'Should be ignored / OTP',
  ];

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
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
              'Report Incorrect SMS Parsing',
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: AppColor.primaryText(context),
            ),
            SizedBox(height: 4.h),
            appTextView(
              'Saved locally on your device for parser diagnostics. Zero data is transmitted externally.',
              fontSize: 12.sp,
              color: AppColor.secondaryText(context),
            ),
            SizedBox(height: 14.h),
            Wrap(
              spacing: 8.w,
              runSpacing: 8.h,
              children: _issues.map((issue) {
                return appButton(
                  onPressed: () => setState(() => _selectedIssue = issue),
                  label: issue,
                  variant: AppButtonVariant.chip,
                  isSelected: _selectedIssue == issue,
                );
              }).toList(),
            ),
            SizedBox(height: 14.h),
            TextField(
              controller: _commentCtrl,
              maxLines: 3,
              style: TextStyle(
                fontSize: 13.sp,
                color: AppColor.primaryText(context),
              ),
              decoration: InputDecoration(
                hintText: 'Optional note on what looked wrong...',
                hintStyle: TextStyle(
                  fontSize: 12.5.sp,
                  color: AppColor.secondaryText(context),
                ),
                filled: true,
                fillColor: AppColor.background(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14.r),
                  borderSide: BorderSide(color: AppColor.divider(context)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14.r),
                  borderSide: BorderSide(color: AppColor.divider(context)),
                ),
              ),
            ),
            SizedBox(height: 18.h),
            appButton(
              onPressed: () {
                Navigator.of(context).pop((
                  issueType: _selectedIssue,
                  comment: _commentCtrl.text.trim().isEmpty
                      ? null
                      : _commentCtrl.text.trim(),
                ));
              },
              label: 'Save Local Feedback',
              width: double.infinity,
            ),
          ],
        ),
      ),
    );
  }
}
