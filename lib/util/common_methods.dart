import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/widgets/app_button.dart';
import '../ui/widgets/app_text_view.dart';
import 'app_color.dart';
import 'app_constants.dart';
import 'app_sp.dart';
import 'money_math.dart';

/// Shared reusable helper utilities across SpendTrack.
class CommonMethods {
  CommonMethods._();

  /// Formats an amount in INR using Indian numbering (1,24,500) or international.
  static String formatCurrency(
    double amount, {
    bool showDecimal = false,
    bool showPlusSign = false,
    bool compact = false,
  }) {
    final absAmount = amount.abs();
    final sign = amount < 0
        ? '-'
        : (showPlusSign && amount > 0)
        ? '+'
        : '';

    if (compact) {
      if (absAmount >= 10000000) {
        return '$sign₹${(absAmount / 10000000).toStringAsFixed(2)}Cr';
      }
      if (absAmount >= 100000) {
        return '$sign₹${(absAmount / 100000).toStringAsFixed(2)}L';
      }
      if (absAmount >= 1000) {
        return '$sign₹${(absAmount / 1000).toStringAsFixed(1)}k';
      }
    }

    final locale = AppSp.currencyFormat == 'intl' ? 'en_US' : 'en_IN';
    final paise = MoneyMath.toPaise(absAmount);
    final hasFraction = showDecimal || (paise % 100 != 0);
    final formatter = NumberFormat.currency(
      locale: locale,
      symbol: AppConstants.currencySymbol,
      decimalDigits: hasFraction ? 2 : 0,
    );
    return '$sign${formatter.format(MoneyMath.fromPaise(paise))}';
  }

  static String formatDate(DateTime dt) {
    return DateFormat('dd MMM yyyy').format(dt);
  }

  static String formatDateStr(String dateStr) {
    final parsed = DateTime.tryParse(dateStr);
    if (parsed == null) return dateStr;
    return formatDate(parsed);
  }

  static String formatDateTime(DateTime dt) {
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
  }

  static String formatDateTimeStr(String dateTimeStr) {
    final parsed = DateTime.tryParse(dateTimeStr);
    if (parsed == null) return dateTimeStr;
    return formatDateTime(parsed);
  }

  static String formatTime(DateTime dt) {
    return DateFormat('hh:mm a').format(dt);
  }

  static String formatMonthYear(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) return monthKey;
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    return DateFormat('MMMM yyyy').format(DateTime(year, month));
  }

  static String currentMonthKey([DateTime? dt]) {
    final target = dt ?? DateTime.now();
    return '${target.year}-${target.month.toString().padLeft(2, '0')}';
  }

  static String previousMonthKey(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) return currentMonthKey();
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final prev = DateTime(year, month - 1, 1);
    return currentMonthKey(prev);
  }

  static String nextMonthKey(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length != 2) return currentMonthKey();
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final next = DateTime(year, month + 1, 1);
    return currentMonthKey(next);
  }

  static String formatRelativeDateLabel(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff > 1 && diff < 7) return 'This Week';
    return DateFormat('dd MMM yyyy').format(dt);
  }

  static String formatTimeAgo(DateTime? dt) {
    if (dt == null) return 'Never scanned';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  static String getInitials(String name) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return 'ST';
    final parts = cleaned.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  static ({Color textColor, Color bgColor, String text}) getStatusColors(
    String status, {
    required BuildContext context,
  }) {
    switch (status.toLowerCase()) {
      case AppConstants.typeIncome:
      case AppConstants.typeRefund:
      case AppConstants.smsStatusParsed:
      case AppConstants.smsStatusLinked:
      case 'active':
        return (
          textColor: AppColor.incomeGreen,
          bgColor: AppColor.mintTint(context),
          text: status[0].toUpperCase() + status.substring(1),
        );
      case AppConstants.typeTransfer:
        return (
          textColor: AppColor.transferPurple,
          bgColor: AppColor.transferTint(context),
          text: 'Transfer',
        );
      case AppConstants.smsStatusUnrecognized:
      case AppConstants.smsStatusDuplicate:
      case 'warning':
        return (
          textColor: AppColor.warningAmber,
          bgColor: AppColor.warningTint(context),
          text: status[0].toUpperCase() + status.substring(1),
        );
      case AppConstants.smsStatusIgnored:
        return (
          textColor: AppColor.secondaryText(context),
          bgColor: AppColor.elevatedSurface(context),
          text: 'Ignored',
        );
      case AppConstants.typeExpense:
      default:
        return (
          textColor: AppColor.expenseRed,
          bgColor: AppColor.expenseTint(context),
          text: status[0].toUpperCase() + status.substring(1),
        );
    }
  }

  static Color colorFromHex(String hex) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      return Color(int.parse('FF$cleaned', radix: 16));
    }
    if (cleaned.length == 8) {
      return Color(int.parse(cleaned, radix: 16));
    }
    return AppColor.premiumBlue;
  }

  static String hexFromColor(Color color) {
    final argb = color.toARGB32();
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static IconData categoryIconFromKey(String key) {
    switch (key) {
      case 'food':
        return Icons.restaurant_rounded;
      case 'groceries':
        return Icons.shopping_basket_rounded;
      case 'shopping':
        return Icons.shopping_bag_rounded;
      case 'transport':
        return Icons.directions_car_rounded;
      case 'fuel':
        return Icons.local_gas_station_rounded;
      case 'bills':
        return Icons.receipt_long_rounded;
      case 'entertainment':
        return Icons.movie_rounded;
      case 'healthcare':
        return Icons.medical_services_rounded;
      case 'education':
        return Icons.school_rounded;
      case 'travel':
        return Icons.flight_takeoff_rounded;
      case 'housing':
        return Icons.home_rounded;
      case 'personal':
        return Icons.spa_rounded;
      case 'income':
        return Icons.account_balance_wallet_rounded;
      case 'transfer':
        return Icons.swap_horiz_rounded;
      case 'refund':
        return Icons.replay_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  static void showAppSnackBar(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
        backgroundColor: isError ? AppColor.expenseRed : AppColor.midnightNavy,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14.r),
        ),
        duration: const Duration(seconds: 3),
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_rounded,
              color: isError ? Colors.white : AppColor.electricEmerald,
              size: 19.sp,
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: appTextView(
                message,
                fontSize: 13.sp,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Future<bool> showConfirmDeleteDialog(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Delete',
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: appTextView(
          title,
          fontSize: 17.sp,
          fontWeight: FontWeight.w600,
          color: AppColor.primaryText(ctx),
        ),
        content: appTextView(
          message,
          fontSize: 13.sp,
          fontWeight: FontWeight.w400,
          color: AppColor.secondaryText(ctx),
          height: 1.45,
        ),
        actions: [
          appButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            height: 40.h,
          ),
          appButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            label: confirmLabel,
            variant: AppButtonVariant.danger,
            height: 40.h,
          ),
        ],
      ),
    );
    return result ?? false;
  }

  static Future<bool> showExitDialog(BuildContext context) async {
    return showConfirmDeleteDialog(
      context,
      title: 'Exit SpendTrack?',
      message: 'All your financial data remains safely stored offline on this device.',
      confirmLabel: 'Exit',
    );
  }
}
