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
import '../../widgets/error_state_widget.dart';
import '../../widgets/loading_skeleton_widget.dart';
import 'bloc/transaction_detail_bloc.dart';
import 'widgets/transaction_detail_sheets.dart';

class TransactionDetailPage extends StatefulWidget {
  final int transactionId;

  const TransactionDetailPage({super.key, required this.transactionId});

  @override
  State<TransactionDetailPage> createState() => _TransactionDetailPageState();
}

class _TransactionDetailPageState extends State<TransactionDetailPage> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    context.read<TransactionDetailBloc>().add(
      FetchTransactionDetail(widget.transactionId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColor.background(context),
      body: SafeArea(
        child: BlocConsumer<TransactionDetailBloc, TransactionDetailState>(
          listener: (context, state) {
            if (state is TransactionDetailActionSuccess) {
              CommonMethods.showAppSnackBar(context, state.message);
              if (state.deleted) {
                Navigator.of(context).pop(true);
              } else {
                _load();
              }
            } else if (state is TransactionDetailError) {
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
                  title: 'Transaction Details',
                  showBack: true,
                  actions: [
                    if (state is TransactionDetailLoaded)
                      appButton(
                        onPressed: () async {
                          final edited =
                              await showModalBottomSheet<TransactionModel>(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => EditTransactionSheet(
                                  transaction: state.transaction,
                                  categories: state.categories,
                                ),
                              );
                          if (edited != null && context.mounted) {
                            context.read<TransactionDetailBloc>().add(
                              UpdateTransactionDetail(edited),
                            );
                          }
                        },
                        variant: AppButtonVariant.container,
                        width: 40.w,
                        height: 40.w,
                        padding: EdgeInsets.zero,
                        borderRadius: 12.r,
                        tooltip: 'Edit Transaction',
                        child: Icon(
                          Icons.edit_outlined,
                          size: 18.sp,
                          color: AppColor.primaryText(context),
                        ),
                      ),
                  ],
                ),
                Expanded(child: _buildContent(context, state)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, TransactionDetailState state) {
    if (state is TransactionDetailLoading ||
        state is TransactionDetailInitial) {
      return const LoadingSkeletonWidget(cardCount: 3);
    }

    if (state is TransactionDetailError) {
      return ErrorStateWidget(message: state.errorMessage, onRetry: _load);
    }

    if (state is! TransactionDetailLoaded) {
      return const SizedBox.shrink();
    }

    final tx = state.transaction;
    final cat = state.categories.firstWhere(
      (c) => c.name == tx.categoryName,
      orElse: () => CategoryModel(
        name: tx.categoryName,
        iconKey: 'other',
        colorHex: '#8791A3',
        createdAt: DateTime.now(),
      ),
    );

    final isIncome =
        tx.type == AppConstants.typeIncome ||
        tx.type == AppConstants.typeRefund;
    final isTransfer = tx.type == AppConstants.typeTransfer;
    final amountColor = isIncome
        ? AppColor.incomeGreen
        : isTransfer
        ? AppColor.transferPurple
        : AppColor.expenseRed;

    final statusColors = CommonMethods.getStatusColors(
      tx.type,
      context: context,
    );

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 28.h),
      children: [
        // Hero Amount Card
        Container(
          padding: EdgeInsets.all(20.w),
          decoration: BoxDecoration(
            color: AppColor.surface(context),
            borderRadius: BorderRadius.circular(22.r),
            border: Border.all(color: AppColor.divider(context)),
            boxShadow: [
              BoxShadow(
                color: AppColor.cardShadow(context),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              CategoryIconBadge(
                iconKey: isTransfer ? 'transfer' : cat.iconKey,
                colorHex: isTransfer ? '#8B5CF6' : cat.colorHex,
                size: 56,
                iconSize: 26,
                borderRadius: 18,
              ),
              SizedBox(height: 12.h),
              appTextView(
                tx.merchant,
                fontSize: 18.sp,
                fontWeight: FontWeight.w700,
                color: AppColor.primaryText(context),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 6.h),
              appTextView(
                '${isIncome ? '+' : (tx.isExpense ? '-' : '')}${CommonMethods.formatCurrency(tx.amount, showDecimal: true)}',
                fontSize: 30.sp,
                fontWeight: FontWeight.w700,
                color: amountColor,
                tabularFigures: true,
              ),
              SizedBox(height: 10.h),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
                decoration: BoxDecoration(
                  color: statusColors.bgColor,
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: appTextView(
                  statusColors.text,
                  fontSize: 11.5.sp,
                  fontWeight: FontWeight.w600,
                  color: statusColors.textColor,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 14.h),

        // Metadata Breakdown Card
        Container(
          padding: EdgeInsets.all(16.w),
          decoration: BoxDecoration(
            color: AppColor.surface(context),
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(color: AppColor.divider(context)),
          ),
          child: Column(
            children: [
              _DetailRow(
                label: 'Category',
                value: tx.categoryName,
                trailing: appButton(
                  onPressed: () async {
                    final selected = await showModalBottomSheet<CategoryModel>(
                      context: context,
                      backgroundColor: Colors.transparent,
                      builder: (_) => CategoryPickerSheet(
                        categories: state.categories,
                        currentCategory: tx.categoryName,
                      ),
                    );
                    if (selected != null && context.mounted) {
                      context.read<TransactionDetailBloc>().add(
                        UpdateTransactionDetail(
                          tx.copyWith(
                            categoryId: selected.id,
                            categoryName: selected.name,
                          ),
                        ),
                      );
                    }
                  },
                  label: 'Change',
                  variant: AppButtonVariant.ghost,
                  height: 28.h,
                  padding: EdgeInsets.symmetric(horizontal: 8.w),
                  fontSize: 12.sp,
                  foregroundColor: AppColor.premiumBlue,
                ),
              ),
              Divider(height: 22.h),
              _DetailRow(
                label: 'Date & Time',
                value: CommonMethods.formatDateTime(tx.transactionDate),
              ),
              Divider(height: 22.h),
              _DetailRow(label: 'Payment Method', value: tx.paymentMethod),
              if (tx.accountMask != null || tx.bankName != null) ...[
                Divider(height: 22.h),
                _DetailRow(
                  label: 'Bank / Account',
                  value: [
                    tx.bankName,
                    tx.accountMask,
                  ].whereType<String>().where((s) => s.isNotEmpty).join(' • '),
                ),
              ],
              if (tx.referenceNumber != null &&
                  tx.referenceNumber!.isNotEmpty) ...[
                Divider(height: 22.h),
                _DetailRow(label: 'Reference No.', value: tx.referenceNumber!),
              ],
              Divider(height: 22.h),
              _DetailRow(
                label: 'Detection Source',
                value: tx.isAutoDetected
                    ? 'Auto-detected via SMS (${tx.smsSender ?? 'Bank'})'
                    : 'Manual Entry',
              ),
              if (tx.notes != null && tx.notes!.isNotEmpty) ...[
                Divider(height: 22.h),
                _DetailRow(label: 'Notes', value: tx.notes!),
              ],
            ],
          ),
        ),

        // Original SMS Preview
        if (tx.originalSms != null && tx.originalSms!.isNotEmpty) ...[
          SizedBox(height: 14.h),
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: AppColor.surface(context),
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(color: AppColor.divider(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.sms_outlined,
                      size: 16.sp,
                      color: AppColor.premiumBlue,
                    ),
                    SizedBox(width: 8.w),
                    appTextView(
                      'Original Bank SMS',
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w600,
                      color: AppColor.primaryText(context),
                    ),
                    const Spacer(),
                    if (tx.smsSender != null)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 3.h,
                        ),
                        decoration: BoxDecoration(
                          color: AppColor.blueTint(context),
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: appTextView(
                          tx.smsSender!,
                          fontSize: 10.5.sp,
                          fontWeight: FontWeight.w600,
                          color: AppColor.premiumBlue,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 10.h),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: AppColor.background(context),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: appTextView(
                    tx.originalSms!,
                    fontSize: 12.sp,
                    color: AppColor.secondaryText(context),
                    height: 1.5,
                  ),
                ),
                if (tx.isReported) ...[
                  SizedBox(height: 8.h),
                  appTextView(
                    'Parse feedback recorded locally',
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColor.warningAmber,
                  ),
                ],
              ],
            ),
          ),
        ],
        SizedBox(height: 18.h),

        // Quick Actions Row
        Row(
          children: [
            Expanded(
              child: appButton(
                onPressed: isTransfer
                    ? null
                    : () {
                        context.read<TransactionDetailBloc>().add(
                          UpdateTransactionDetail(
                            tx.copyWith(type: AppConstants.typeTransfer),
                          ),
                        );
                      },
                isDisabled: isTransfer,
                label: isTransfer ? 'Marked Transfer' : 'Mark as Transfer',
                icon: Icons.swap_horiz_rounded,
                variant: AppButtonVariant.secondary,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: appButton(
                onPressed: () async {
                  if (tx.id == null) return;
                  final confirmed = await CommonMethods.showConfirmDeleteDialog(
                    context,
                    title: 'Delete Transaction?',
                    message:
                        'This removes ${tx.merchant} (${CommonMethods.formatCurrency(tx.amount)}) from your local database.',
                  );
                  if (confirmed && context.mounted) {
                    context.read<TransactionDetailBloc>().add(
                      DeleteTransactionDetail(tx.id!),
                    );
                  }
                },
                label: 'Delete',
                icon: Icons.delete_outline_rounded,
                variant: AppButtonVariant.danger,
              ),
            ),
          ],
        ),

        if (tx.isAutoDetected) ...[
          SizedBox(height: 10.h),
          appButton(
            onPressed: () async {
              if (tx.id == null) return;
              final result =
                  await showModalBottomSheet<
                    ({String issueType, String? comment})
                  >(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const ReportParseIssueSheet(),
                  );
              if (result != null && context.mounted) {
                context.read<TransactionDetailBloc>().add(
                  ReportTransactionParseIssue(
                    transactionId: tx.id!,
                    issueType: result.issueType,
                    comment: result.comment,
                  ),
                );
              }
            },
            label: 'Report Incorrectly Parsed Transaction',
            icon: Icons.flag_outlined,
            variant: AppButtonVariant.outlined,
            width: double.infinity,
          ),
        ],
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;

  const _DetailRow({required this.label, required this.value, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 2,
          child: appTextView(
            label,
            fontSize: 12.5.sp,
            fontWeight: FontWeight.w500,
            color: AppColor.secondaryText(context),
          ),
        ),
        Expanded(
          flex: 3,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: appTextView(
                  value,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w600,
                  color: AppColor.primaryText(context),
                  textAlign: TextAlign.right,
                ),
              ),
              if (trailing != null) ...[SizedBox(width: 4.w), trailing!],
            ],
          ),
        ),
      ],
    );
  }
}
