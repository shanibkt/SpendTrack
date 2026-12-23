import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/transaction/transaction_model.dart';
import '../../../util/app_color.dart';
import '../../../util/app_constants.dart';
import '../../../util/common_methods.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/category_icon_badge.dart';
import '../categories/widgets/category_editor_sheet.dart';
import 'bloc/add_expense_bloc.dart';

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({super.key});

  @override
  State<AddExpensePage> createState() => _AddExpensePageState();
}

class _AddExpensePageState extends State<AddExpensePage> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  String _type = AppConstants.typeExpense;
  String _selectedCategoryName = 'Food & Dining';
  String? _selectedCategoryId;
  String _paymentMethod = 'UPI';
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    context.read<AddExpenseBloc>().add(const LoadAddExpenseCategories());
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _openCategoryEditor() async {
    final res = await showModalBottomSheet<CategoryModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const CategoryEditorSheet(),
    );
    if (res == null || !mounted) return;
    context.read<AddExpenseBloc>().add(CreateNewCategory(res));
    setState(() {
      _selectedCategoryName = res.name;
      _selectedCategoryId = res.id;
    });
  }

  void _saveTransaction(List<CategoryModel> categories) {
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) {
      CommonMethods.showAppSnackBar(
        context,
        'Please enter a valid amount greater than ₹0',
        isError: true,
      );
      return;
    }
    final merchant = _notesCtrl.text.trim().isEmpty
        ? _selectedCategoryName
        : _notesCtrl.text.trim();

    final chosenCat = categories.firstWhere(
      (c) => c.name == _selectedCategoryName,
      orElse: () => categories.isNotEmpty
          ? categories.first
          : CategoryModel(
              name: _selectedCategoryName,
              iconKey: 'other',
              colorHex: '#8791A3',
              createdAt: DateTime.now(),
            ),
    );

    final now = DateTime.now();
    final tx = TransactionModel(
      amount: amount,
      type: _type,
      categoryId: _selectedCategoryId ?? chosenCat.id,
      categoryName: chosenCat.name,
      merchant: merchant,
      transactionDate: _selectedDate,
      paymentMethod: _paymentMethod,
      detectionSource: AppConstants.sourceManual,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      createdAt: now,
      updatedAt: now,
    );

    context.read<AddExpenseBloc>().add(SaveManualTransaction(tx));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocConsumer<AddExpenseBloc, AddExpenseState>(
          listener: (context, state) {
            if (state is AddExpenseSuccess) {
              CommonMethods.showAppSnackBar(context, state.message);
              Navigator.of(context).pop(true);
            } else if (state is AddExpenseError) {
              CommonMethods.showAppSnackBar(
                context,
                state.errorMessage,
                isError: true,
              );
            }
          },
          builder: (context, state) {
            final categories = state is AddExpenseReady
                ? state.categories
                : <CategoryModel>[];
            final isSaving = state is AddExpenseSaving;

            return Column(
              children: [
                AppHeader(
                  title: 'Add Transaction',
                  subtitle: 'Record manual expense or income',
                  showBack: true,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 24.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Type Selector Header Card
                        Container(
                          padding: EdgeInsets.all(4.w),
                          decoration: BoxDecoration(
                            color: AppColor.surface(context),
                            borderRadius: BorderRadius.circular(16.r),
                            border: Border.all(color: AppColor.divider(context)),
                          ),
                          child: Row(
                            children:
                                [
                                  (AppConstants.typeExpense, 'Expense'),
                                  (AppConstants.typeIncome, 'Income'),
                                  (AppConstants.typeTransfer, 'Transfer'),
                                  (AppConstants.typeRefund, 'Refund'),
                                ].map((t) {
                                  final isSel = _type == t.$1;
                                  return Expanded(
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 2.w,
                                      ),
                                      child: appButton(
                                        onPressed: () =>
                                            setState(() => _type = t.$1),
                                        label: t.$2,
                                        variant: AppButtonVariant.chip,
                                        isSelected: isSel,
                                        padding: EdgeInsets.symmetric(
                                          vertical: 10.h,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Amount Card
                        Container(
                          padding: EdgeInsets.all(20.w),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                AppColor.midnightNavy,
                                Color(0xFF192949),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20.r),
                            boxShadow: [
                              BoxShadow(
                                color: AppColor.midnightNavy.withValues(
                                  alpha: 0.15,
                                ),
                                blurRadius: 12,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              appTextView(
                                'AMOUNT',
                                fontSize: 11.sp,
                                fontWeight: FontWeight.w700,
                                color: Colors.white70,
                              ),
                              SizedBox(height: 8.h),
                              TextField(
                                controller: _amountCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'^(\d+)?\.?\d{0,2}$'),
                                  ),
                                ],
                                style: TextStyle(
                                  fontSize: 32.sp,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                                decoration: InputDecoration(
                                  hintText: '0.00',
                                  hintStyle: TextStyle(
                                    fontSize: 32.sp,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white30,
                                  ),
                                  prefixText: '₹ ',
                                  prefixStyle: TextStyle(
                                    fontSize: 32.sp,
                                    fontWeight: FontWeight.w800,
                                    color: AppColor.electricEmerald,
                                  ),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Categories Section (Space-efficient Wrap)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _sectionTitle('Category'),
                            appButton(
                              onPressed: _openCategoryEditor,
                              label: 'Add Category',
                              icon: Icons.add_rounded,
                              variant: AppButtonVariant.secondary,
                              height: 30.h,
                              padding: EdgeInsets.symmetric(horizontal: 10.w),
                              fontSize: 11.sp,
                            ),
                          ],
                        ),
                        SizedBox(height: 8.h),
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(10.w),
                          decoration: BoxDecoration(
                            color: AppColor.surface(context),
                            borderRadius: BorderRadius.circular(16.r),
                            border: Border.all(color: AppColor.divider(context)),
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: 200.h),
                            child: SingleChildScrollView(
                              physics: const BouncingScrollPhysics(),
                              child: Wrap(
                                spacing: 8.w,
                                runSpacing: 8.h,
                                children: categories.map((cat) {
                                  final isSel =
                                      cat.name == _selectedCategoryName;
                                  final accent = CommonMethods.colorFromHex(
                                    cat.colorHex,
                                  );
                                  return appButton(
                                    onPressed: () => setState(() {
                                      _selectedCategoryName = cat.name;
                                      _selectedCategoryId = cat.id;
                                    }),
                                    variant: AppButtonVariant.container,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 10.w,
                                      vertical: 6.h,
                                    ),
                                    borderRadius: 12.r,
                                    borderColor: isSel
                                        ? accent
                                        : AppColor.divider(context),
                                    backgroundColor: isSel
                                        ? accent.withValues(alpha: 0.12)
                                        : AppColor.background(context),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CategoryIconBadge(
                                          iconKey: cat.iconKey,
                                          colorHex: cat.colorHex,
                                          size: 24,
                                          iconSize: 13,
                                        ),
                                        SizedBox(width: 6.w),
                                        appTextView(
                                          cat.name,
                                          fontSize: 11.sp,
                                          fontWeight: isSel
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: AppColor.primaryText(context),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 16.h),

                        // Date & Payment Method Row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _sectionTitle('Date & Time'),
                                  SizedBox(height: 8.h),
                                  appButton(
                                    onPressed: () async {
                                      final pickedDate = await showDatePicker(
                                        context: context,
                                        initialDate: _selectedDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime.now(),
                                      );
                                      if (pickedDate != null && context.mounted) {
                                        final pickedTime = await showTimePicker(
                                          context: context,
                                          initialTime: TimeOfDay.fromDateTime(
                                            _selectedDate,
                                          ),
                                        );
                                        if (pickedTime != null) {
                                          setState(() {
                                            _selectedDate = DateTime(
                                              pickedDate.year,
                                              pickedDate.month,
                                              pickedDate.day,
                                              pickedTime.hour,
                                              pickedTime.minute,
                                            );
                                          });
                                        } else {
                                          setState(() {
                                            _selectedDate = DateTime(
                                              pickedDate.year,
                                              pickedDate.month,
                                              pickedDate.day,
                                              _selectedDate.hour,
                                              _selectedDate.minute,
                                            );
                                          });
                                        }
                                      }
                                    },
                                    variant: AppButtonVariant.container,
                                    width: double.infinity,
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 14.w,
                                      vertical: 14.h,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.schedule_rounded,
                                          size: 18.sp,
                                          color: AppColor.premiumBlue,
                                        ),
                                        SizedBox(width: 10.w),
                                        Expanded(
                                          child: appTextView(
                                            CommonMethods.formatDateTime(
                                              _selectedDate,
                                            ),
                                            fontSize: 13.sp,
                                            fontWeight: FontWeight.w600,
                                            color: AppColor.primaryText(
                                              context,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 16.h),

                        // Payment Method
                        _sectionTitle('Payment Method'),
                        SizedBox(height: 8.h),
                        Wrap(
                          spacing: 8.w,
                          runSpacing: 8.h,
                          children: AppConstants.paymentMethods.map((method) {
                            return appButton(
                              onPressed: () =>
                                  setState(() => _paymentMethod = method),
                              label: method,
                              variant: AppButtonVariant.chip,
                              isSelected: _paymentMethod == method,
                            );
                          }).toList(),
                        ),
                        SizedBox(height: 16.h),

                        // Notes
                        _sectionTitle('Notes (Optional)'),
                        SizedBox(height: 8.h),
                        TextField(
                          controller: _notesCtrl,
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: 13.5.sp,
                            color: AppColor.primaryText(context),
                          ),
                          decoration: InputDecoration(
                            hintText: 'Add any extra details or reference notes...',
                            filled: true,
                            fillColor: AppColor.surface(context),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: BorderSide(
                                color: AppColor.divider(context),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: BorderSide(
                                color: AppColor.divider(context),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14.r),
                              borderSide: BorderSide(
                                color: AppColor.premiumBlue,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 24.h),

                        // Save Button
                        appButton(
                          onPressed: () => _saveTransaction(categories),
                          label: 'Save Transaction',
                          icon: Icons.check_circle_outline_rounded,
                          isLoading: isSaving,
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return appTextView(
      title,
      fontSize: 13.sp,
      fontWeight: FontWeight.w600,
      color: AppColor.primaryText(context),
    );
  }
}
