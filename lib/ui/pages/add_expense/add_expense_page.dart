import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/category/category_model.dart';
import '../../../data/models/transaction/transaction_model.dart';
import '../../../util/app_color.dart';
import '../../../util/app_constants.dart';
import '../../../util/common_methods.dart';
import '../../../util/money_math.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_header.dart';
import '../../widgets/app_text_view.dart';
import '../../widgets/category_icon_badge.dart';
import 'bloc/add_expense_bloc.dart';
import 'widgets/custom_numeric_keypad.dart';

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({super.key});

  @override
  State<AddExpensePage> createState() => _AddExpensePageState();
}

class _AddExpensePageState extends State<AddExpensePage> {
  final TextEditingController _merchantCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  String _expression = '';
  String _type = AppConstants.typeExpense;
  String _selectedCategoryName = 'Food & Dining';
  int? _selectedCategoryId;
  String _paymentMethod = 'UPI';
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    context.read<AddExpenseBloc>().add(const LoadAddExpenseCategories());
  }

  @override
  void dispose() {
    _merchantCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double _evaluateExpression(String expr) {
    if (expr.isEmpty) return 0;
    final sanitized = expr.replaceAll(' ', '');
    final tokens = <String>[];
    final buffer = StringBuffer();
    for (int i = 0; i < sanitized.length; i++) {
      final ch = sanitized[i];
      if ((ch == '+' || ch == '-') && buffer.isNotEmpty) {
        tokens.add(buffer.toString());
        tokens.add(ch);
        buffer.clear();
      } else {
        buffer.write(ch);
      }
    }
    if (buffer.isNotEmpty) tokens.add(buffer.toString());
    if (tokens.isEmpty) return 0;

    int resultPaise = MoneyMath.toPaise(double.tryParse(tokens.first) ?? 0);
    for (int i = 1; i + 1 < tokens.length; i += 2) {
      final op = tokens[i];
      final valPaise = MoneyMath.toPaise(double.tryParse(tokens[i + 1]) ?? 0);
      if (op == '+') resultPaise += valPaise;
      if (op == '-') resultPaise -= valPaise;
    }
    return resultPaise <= 0 ? 0 : MoneyMath.fromPaise(resultPaise);
  }

  void _onKeyTap(String key) {
    setState(() {
      if ((key == '+' || key == '-') &&
          (_expression.isEmpty ||
              _expression.endsWith('+') ||
              _expression.endsWith('-'))) {
        return;
      }
      final parts = _expression.split(RegExp(r'[+-]'));
      final currentTerm = parts.last;
      if (key == '.') {
        if (currentTerm.contains('.')) return;
        if (currentTerm.isEmpty) {
          _expression += '0.';
          return;
        }
      } else if (key != '+' && key != '-' && currentTerm.contains('.')) {
        final decimals = currentTerm.split('.').last;
        if (decimals.length + key.length > 2) return;
      }
      if (_expression.length >= 16) return;
      _expression += key;
    });
  }

  void _onBackspace() {
    if (_expression.isEmpty) return;
    setState(() {
      _expression = _expression.substring(0, _expression.length - 1);
    });
  }

  void _saveTransaction(List<CategoryModel> categories) {
    final amount = _evaluateExpression(_expression);
    if (amount <= 0) {
      CommonMethods.showAppSnackBar(
        context,
        'Enter an amount greater than ₹0',
        isError: true,
      );
      return;
    }
    final merchant = _merchantCtrl.text.trim().isEmpty
        ? _selectedCategoryName
        : _merchantCtrl.text.trim();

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
    final computed = _evaluateExpression(_expression);
    final hasOperator = _expression.contains('+') || _expression.contains('-');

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
                  subtitle: 'Saved locally on device',
                  showBack: true,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 16.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Type Selector
                        Row(
                          children:
                              [
                                (AppConstants.typeExpense, 'Expense'),
                                (AppConstants.typeIncome, 'Income'),
                                (AppConstants.typeTransfer, 'Transfer'),
                                (AppConstants.typeRefund, 'Refund'),
                              ].map((t) {
                                return Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 3.w,
                                    ),
                                    child: appButton(
                                      onPressed: () =>
                                          setState(() => _type = t.$1),
                                      label: t.$2,
                                      variant: AppButtonVariant.chip,
                                      isSelected: _type == t.$1,
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 4.w,
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                        ),
                        SizedBox(height: 14.h),

                        // Large Amount Display Card
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(
                            horizontal: 20.w,
                            vertical: 18.h,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                AppColor.midnightNavy,
                                Color(0xFF192949),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(22.r),
                          ),
                          child: Column(
                            children: [
                              appTextView(
                                'Amount (INR)',
                                fontSize: 11.5.sp,
                                color: Colors.white70,
                              ),
                              SizedBox(height: 6.h),
                              appTextView(
                                _expression.isEmpty
                                    ? '₹0'
                                    : CommonMethods.formatCurrency(
                                        computed,
                                        showDecimal: computed % 1 != 0,
                                      ),
                                fontSize: 34.sp,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                tabularFigures: true,
                              ),
                              if (hasOperator) ...[
                                SizedBox(height: 4.h),
                                appTextView(
                                  'Expression: $_expression',
                                  fontSize: 11.5.sp,
                                  color: AppColor.electricEmerald,
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: 12.h),

                        // Custom Calculator Keypad
                        CustomNumericKeypad(
                          onKeyTap: _onKeyTap,
                          onBackspace: _onBackspace,
                          onClear: () => setState(() => _expression = ''),
                          onEvaluate: () {
                            setState(() {
                              _expression = computed > 0
                                  ? computed.toStringAsFixed(
                                      computed % 1 == 0 ? 0 : 2,
                                    )
                                  : '';
                            });
                          },
                        ),
                        SizedBox(height: 14.h),

                        // Merchant Input
                        TextField(
                          controller: _merchantCtrl,
                          style: TextStyle(
                            fontSize: 13.5.sp,
                            fontWeight: FontWeight.w500,
                            color: AppColor.primaryText(context),
                          ),
                          decoration: InputDecoration(
                            labelText: 'Merchant or Description',
                            hintText: 'e.g., Swiggy, Metro Card, Pharmacy',
                            prefixIcon: Icon(
                              Icons.storefront_rounded,
                              size: 19.sp,
                              color: AppColor.premiumBlue,
                            ),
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
                          ),
                        ),
                        SizedBox(height: 14.h),

                        // Categories Horizontal Selector
                        appTextView(
                          'Category',
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                          color: AppColor.primaryText(context),
                        ),
                        SizedBox(height: 8.h),
                        SizedBox(
                          height: 84.h,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: categories.length,
                            separatorBuilder: (_, _) => SizedBox(width: 8.w),
                            itemBuilder: (_, i) {
                              final cat = categories[i];
                              final isSel = cat.name == _selectedCategoryName;
                              final accent = CommonMethods.colorFromHex(
                                cat.colorHex,
                              );
                              return appButton(
                                onPressed: () => setState(() {
                                  _selectedCategoryName = cat.name;
                                  _selectedCategoryId = cat.id;
                                }),
                                variant: AppButtonVariant.container,
                                width: 82.w,
                                padding: EdgeInsets.all(8.w),
                                borderRadius: 16.r,
                                borderColor: isSel
                                    ? accent
                                    : AppColor.divider(context),
                                backgroundColor: isSel
                                    ? accent.withValues(alpha: 0.12)
                                    : AppColor.surface(context),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CategoryIconBadge(
                                      iconKey: cat.iconKey,
                                      colorHex: cat.colorHex,
                                      size: 34,
                                      iconSize: 17,
                                    ),
                                    SizedBox(height: 5.h),
                                    appTextView(
                                      cat.name,
                                      fontSize: 10.5.sp,
                                      fontWeight: isSel
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: AppColor.primaryText(context),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        SizedBox(height: 14.h),

                        // Date & Payment Method
                        Row(
                          children: [
                            Expanded(
                              child: appButton(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _selectedDate,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime.now(),
                                  );
                                  if (picked != null) {
                                    setState(() {
                                      _selectedDate = DateTime(
                                        picked.year,
                                        picked.month,
                                        picked.day,
                                        _selectedDate.hour,
                                        _selectedDate.minute,
                                      );
                                    });
                                  }
                                },
                                variant: AppButtonVariant.container,
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12.w,
                                  vertical: 12.h,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.calendar_today_rounded,
                                      size: 16.sp,
                                      color: AppColor.premiumBlue,
                                    ),
                                    SizedBox(width: 8.w),
                                    Expanded(
                                      child: appTextView(
                                        CommonMethods.formatDate(_selectedDate),
                                        fontSize: 12.5.sp,
                                        fontWeight: FontWeight.w600,
                                        color: AppColor.primaryText(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 12.h),
                        appTextView(
                          'Payment Method',
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                          color: AppColor.primaryText(context),
                        ),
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
                        SizedBox(height: 12.h),
                        TextField(
                          controller: _notesCtrl,
                          maxLines: 2,
                          style: TextStyle(
                            fontSize: 13.sp,
                            color: AppColor.primaryText(context),
                          ),
                          decoration: InputDecoration(
                            labelText: 'Notes (Optional)',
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
                          ),
                        ),
                        SizedBox(height: 18.h),
                        appButton(
                          onPressed: () => _saveTransaction(categories),
                          label: 'Save Transaction',
                          icon: Icons.check_circle_outline_rounded,
                          isLoading: isSaving,
                          width: double.infinity,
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
}
