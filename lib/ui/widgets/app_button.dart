import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../util/app_color.dart';
import 'app_text_view.dart';

enum AppButtonVariant {
  primary,
  secondary,
  outlined,
  ghost,
  danger,
  chip,
  container,
  fab,
}

/// Mandatory reusable button widget replacing ElevatedButton, TextButton,
/// OutlinedButton, IconButton, and interactive container buttons.
Widget appButton({
  Key? key,
  required VoidCallback? onPressed,
  String? label,
  Widget? child,
  IconData? icon,
  IconData? trailingIcon,
  AppButtonVariant variant = AppButtonVariant.primary,
  bool isLoading = false,
  bool isDisabled = false,
  bool isSelected = false,
  bool enableHaptics = true,
  double? width,
  double? height,
  double? borderRadius,
  EdgeInsetsGeometry? padding,
  Color? backgroundColor,
  Color? foregroundColor,
  Color? borderColor,
  Gradient? gradient,
  List<BoxShadow>? boxShadow,
  double? fontSize,
  FontWeight? fontWeight,
  double? iconSize,
  String? tooltip,
}) {
  return AppButtonWidget(
    key: key,
    onPressed: onPressed,
    label: label,
    icon: icon,
    trailingIcon: trailingIcon,
    variant: variant,
    isLoading: isLoading,
    isDisabled: isDisabled,
    isSelected: isSelected,
    enableHaptics: enableHaptics,
    width: width,
    height: height,
    borderRadius: borderRadius,
    padding: padding,
    backgroundColor: backgroundColor,
    foregroundColor: foregroundColor,
    borderColor: borderColor,
    gradient: gradient,
    boxShadow: boxShadow,
    fontSize: fontSize,
    fontWeight: fontWeight,
    iconSize: iconSize,
    tooltip: tooltip,
    child: child,
  );
}

class AppButtonWidget extends StatefulWidget {
  final VoidCallback? onPressed;
  final String? label;
  final Widget? child;
  final IconData? icon;
  final IconData? trailingIcon;
  final AppButtonVariant variant;
  final bool isLoading;
  final bool isDisabled;
  final bool isSelected;
  final bool enableHaptics;
  final double? width;
  final double? height;
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;
  final Gradient? gradient;
  final List<BoxShadow>? boxShadow;
  final double? fontSize;
  final FontWeight? fontWeight;
  final double? iconSize;
  final String? tooltip;

  const AppButtonWidget({
    super.key,
    required this.onPressed,
    this.label,
    this.child,
    this.icon,
    this.trailingIcon,
    this.variant = AppButtonVariant.primary,
    this.isLoading = false,
    this.isDisabled = false,
    this.isSelected = false,
    this.enableHaptics = true,
    this.width,
    this.height,
    this.borderRadius,
    this.padding,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
    this.gradient,
    this.boxShadow,
    this.fontSize,
    this.fontWeight,
    this.iconSize,
    this.tooltip,
  });

  @override
  State<AppButtonWidget> createState() => _AppButtonWidgetState();
}

class _AppButtonWidgetState extends State<AppButtonWidget> {
  bool _isPressed = false;

  bool get _interactive =>
      widget.onPressed != null && !widget.isDisabled && !widget.isLoading;

  void _handleTapDown(TapDownDetails _) {
    if (!_interactive) return;
    setState(() => _isPressed = true);
  }

  void _handleTapUp(TapUpDetails _) {
    if (_isPressed) setState(() => _isPressed = false);
  }

  void _handleTapCancel() {
    if (_isPressed) setState(() => _isPressed = false);
  }

  void _handleTap() {
    if (!_interactive) return;
    if (widget.enableHaptics) {
      HapticFeedback.selectionClick();
    }
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColor.isDark(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final resolvedBg = _resolveBackground(context, isDark);
    final resolvedFg = _resolveForeground(context, isDark);
    final resolvedBorder = _resolveBorder(context, isDark);
    final resolvedRadius = _resolveRadius();
    final resolvedPadding = _resolvePadding();

    final content =
        widget.child ??
        Row(
          mainAxisSize: widget.width != null
              ? MainAxisSize.max
              : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.isLoading) ...[
              SizedBox(
                width: 16.w,
                height: 16.w,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(resolvedFg),
                ),
              ),
              if (widget.label != null) SizedBox(width: 8.w),
            ] else if (widget.icon != null) ...[
              Icon(
                widget.icon,
                size:
                    widget.iconSize ??
                    (widget.variant == AppButtonVariant.fab ? 24.sp : 18.sp),
                color: resolvedFg,
              ),
              if (widget.label != null) SizedBox(width: 8.w),
            ],
            if (widget.label != null)
              Flexible(
                child: appTextView(
                  widget.label!,
                  fontSize:
                      widget.fontSize ??
                      (widget.variant == AppButtonVariant.chip ? 12.sp : 14.sp),
                  fontWeight: widget.fontWeight ?? FontWeight.w600,
                  color: resolvedFg,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (widget.trailingIcon != null && !widget.isLoading) ...[
              SizedBox(width: 6.w),
              Icon(
                widget.trailingIcon,
                size: widget.iconSize ?? 17.sp,
                color: resolvedFg,
              ),
            ],
          ],
        );

    final buttonBody = AnimatedScale(
      scale: (_isPressed && !disableAnimations) ? 0.965 : 1.0,
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: widget.isDisabled ? 0.52 : 1.0,
        duration: const Duration(milliseconds: 150),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(resolvedRadius),
          child: Ink(
            width: widget.width,
            height:
                widget.height ??
                (widget.child != null ? null : _defaultHeight()),
            decoration: BoxDecoration(
              color: widget.gradient == null ? resolvedBg : null,
              gradient: widget.gradient,
              borderRadius: BorderRadius.circular(resolvedRadius),
              border: resolvedBorder,
              boxShadow: widget.boxShadow ?? _defaultShadow(context),
            ),
            child: InkWell(
              onTap: _interactive ? _handleTap : null,
              onTapDown: _handleTapDown,
              onTapUp: _handleTapUp,
              onTapCancel: _handleTapCancel,
              borderRadius: BorderRadius.circular(resolvedRadius),
              child: Padding(
                padding: resolvedPadding,
                child: Center(
                  widthFactor: widget.width == null ? 1.0 : null,
                  heightFactor: (widget.height == null && widget.child != null)
                      ? 1.0
                      : null,
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return Tooltip(message: widget.tooltip!, child: buttonBody);
    }
    return buttonBody;
  }

  double? _defaultHeight() {
    switch (widget.variant) {
      case AppButtonVariant.primary:
      case AppButtonVariant.secondary:
      case AppButtonVariant.outlined:
      case AppButtonVariant.danger:
        return 50.h;
      case AppButtonVariant.ghost:
        return 40.h;
      case AppButtonVariant.chip:
        return 36.h;
      case AppButtonVariant.fab:
        return 56.h;
      case AppButtonVariant.container:
        return null;
    }
  }

  double _resolveRadius() {
    if (widget.borderRadius != null) return widget.borderRadius!;
    switch (widget.variant) {
      case AppButtonVariant.chip:
        return 20.r;
      case AppButtonVariant.fab:
        return 18.r;
      case AppButtonVariant.container:
        return 18.r;
      default:
        return 14.r;
    }
  }

  EdgeInsetsGeometry _resolvePadding() {
    if (widget.padding != null) return widget.padding!;
    switch (widget.variant) {
      case AppButtonVariant.chip:
        return EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h);
      case AppButtonVariant.ghost:
        return EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h);
      case AppButtonVariant.fab:
        return EdgeInsets.symmetric(horizontal: 18.w, vertical: 14.h);
      case AppButtonVariant.container:
        return EdgeInsets.all(14.w);
      default:
        return EdgeInsets.symmetric(horizontal: 18.w, vertical: 12.h);
    }
  }

  Color _resolveBackground(BuildContext context, bool isDark) {
    if (widget.backgroundColor != null) return widget.backgroundColor!;
    switch (widget.variant) {
      case AppButtonVariant.primary:
        return isDark ? AppColor.electricEmerald : AppColor.midnightNavy;
      case AppButtonVariant.secondary:
        return AppColor.mintTint(context);
      case AppButtonVariant.outlined:
      case AppButtonVariant.ghost:
        return Colors.transparent;
      case AppButtonVariant.danger:
        return AppColor.expenseTint(context);
      case AppButtonVariant.chip:
        if (widget.isSelected) {
          return isDark ? AppColor.electricEmerald : AppColor.midnightNavy;
        }
        return AppColor.surface(context);
      case AppButtonVariant.container:
        return AppColor.surface(context);
      case AppButtonVariant.fab:
        return AppColor.electricEmerald;
    }
  }

  Color _resolveForeground(BuildContext context, bool isDark) {
    if (widget.foregroundColor != null) return widget.foregroundColor!;
    switch (widget.variant) {
      case AppButtonVariant.primary:
        return isDark ? AppColor.midnightNavy : Colors.white;
      case AppButtonVariant.secondary:
        return isDark ? AppColor.electricEmerald : AppColor.emeraldDark;
      case AppButtonVariant.outlined:
      case AppButtonVariant.ghost:
      case AppButtonVariant.container:
        return AppColor.primaryText(context);
      case AppButtonVariant.danger:
        return AppColor.expenseRed;
      case AppButtonVariant.chip:
        if (widget.isSelected) {
          return isDark ? AppColor.midnightNavy : Colors.white;
        }
        return AppColor.secondaryText(context);
      case AppButtonVariant.fab:
        return Colors.white;
    }
  }

  Border? _resolveBorder(BuildContext context, bool isDark) {
    if (widget.borderColor != null) {
      return Border.all(color: widget.borderColor!, width: 1.2);
    }
    switch (widget.variant) {
      case AppButtonVariant.outlined:
        return Border.all(color: AppColor.divider(context), width: 1.3);
      case AppButtonVariant.chip:
        if (widget.isSelected) return null;
        return Border.all(color: AppColor.divider(context), width: 1.0);
      case AppButtonVariant.container:
        return Border.all(color: AppColor.divider(context), width: 1.0);
      default:
        return null;
    }
  }

  List<BoxShadow>? _defaultShadow(BuildContext context) {
    if (widget.variant == AppButtonVariant.fab) {
      return [
        BoxShadow(
          color: AppColor.electricEmerald.withValues(alpha: 0.34),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ];
    }
    if (widget.variant == AppButtonVariant.primary &&
        !AppColor.isDark(context)) {
      return [
        BoxShadow(
          color: AppColor.midnightNavy.withValues(alpha: 0.16),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ];
    }
    return null;
  }
}
