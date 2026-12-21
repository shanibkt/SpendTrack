import 'dart:math' as math;

import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/category/category_model.dart';
import '../../data/models/dashboard/dashboard_summary_model.dart';
import '../../util/app_color.dart';
import '../../util/common_methods.dart';
import 'app_text_view.dart';

/// Smooth animated bezier spending line & gradient area chart with tap inspection.
class AnimatedSpendingAreaChart extends StatefulWidget {
  final List<DailySpendPoint> points;
  final Color lineColor;
  final double height;

  const AnimatedSpendingAreaChart({
    super.key,
    required this.points,
    this.lineColor = AppColor.premiumBlue,
    this.height = 175,
  });

  @override
  State<AnimatedSpendingAreaChart> createState() =>
      _AnimatedSpendingAreaChartState();
}

class _AnimatedSpendingAreaChartState extends State<AnimatedSpendingAreaChart> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height.h,
        child: Center(
          child: appTextView(
            'No spending activity for this window',
            fontSize: 12.sp,
            color: AppColor.secondaryText(context),
          ),
        ),
      );
    }

    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final selectedIdx =
        _selectedIndex != null && _selectedIndex! < widget.points.length
        ? _selectedIndex!
        : widget.points.length - 1;
    final activePoint = widget.points[selectedIdx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            appTextView(
              '${activePoint.label} • ${CommonMethods.formatDate(activePoint.date)}',
              fontSize: 11.5.sp,
              fontWeight: FontWeight.w500,
              color: AppColor.secondaryText(context),
            ),
            appTextView(
              CommonMethods.formatCurrency(activePoint.expense),
              fontSize: 13.sp,
              fontWeight: FontWeight.w700,
              color: widget.lineColor,
              tabularFigures: true,
            ),
          ],
        ),
        SizedBox(height: 10.h),
        GestureDetector(
          onTapDown: (details) => _selectFromOffset(details.localPosition),
          onHorizontalDragUpdate: (details) =>
              _selectFromOffset(details.localPosition),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 680),
                curve: Curves.easeOutCubic,
                builder: (context, progress, _) {
                  return CustomPaint(
                    size: Size(constraints.maxWidth, widget.height.h),
                    painter: _AreaChartPainter(
                      points: widget.points,
                      progress: progress,
                      selectedIndex: selectedIdx,
                      lineColor: widget.lineColor,
                      gridColor: AppColor.divider(context),
                      surfaceColor: AppColor.surface(context),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SizedBox(height: 8.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(widget.points.length, (i) {
            final isSel = i == selectedIdx;
            return appTextView(
              widget.points[i].label,
              fontSize: 10.sp,
              fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
              color: isSel
                  ? AppColor.primaryText(context)
                  : AppColor.secondaryText(context),
            );
          }),
        ),
      ],
    );
  }

  void _selectFromOffset(Offset pos) {
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || widget.points.length <= 1) return;
    final width = renderBox.size.width;
    if (width <= 0) return;
    final step = width / (widget.points.length - 1);
    final idx = (pos.dx / step).round().clamp(0, widget.points.length - 1);
    if (_selectedIndex != idx) {
      setState(() => _selectedIndex = idx);
    }
  }
}

class _AreaChartPainter extends CustomPainter {
  final List<DailySpendPoint> points;
  final double progress;
  final int selectedIndex;
  final Color lineColor;
  final Color gridColor;
  final Color surfaceColor;

  _AreaChartPainter({
    required this.points,
    required this.progress,
    required this.selectedIndex,
    required this.lineColor,
    required this.gridColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final maxVal = points.fold<double>(
      100,
      (prev, e) => math.max(prev, e.expense),
    );
    final topPad = 14.0;
    final bottomPad = 12.0;
    final chartHeight = size.height - topPad - bottomPad;

    // Subtle horizontal grid lines
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (int g = 0; g < 3; g++) {
      final y = topPad + (chartHeight / 2) * g;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final coords = <Offset>[];
    final stepX = points.length > 1 ? size.width / (points.length - 1) : 0.0;
    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1 ? size.width / 2 : i * stepX;
      final ratio = (points[i].expense / maxVal).clamp(0.0, 1.0);
      final animatedY =
          (topPad + chartHeight) - (ratio * chartHeight * progress);
      coords.add(Offset(x, animatedY));
    }

    if (coords.length == 1) {
      canvas.drawCircle(coords.first, 5, Paint()..color = lineColor);
      return;
    }

    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (int i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final ctrlX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(ctrlX, p0.dy, ctrlX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, topPad + chartHeight)
      ..lineTo(coords.first.dx, topPad + chartHeight)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.28),
          lineColor.withValues(alpha: 0.01),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, size.width, chartHeight));

    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);

    // Selected indicator dot & vertical guide
    if (selectedIndex >= 0 && selectedIndex < coords.length) {
      final sel = coords[selectedIndex];
      canvas.drawLine(
        Offset(sel.dx, topPad),
        Offset(sel.dx, topPad + chartHeight),
        Paint()
          ..color = lineColor.withValues(alpha: 0.35)
          ..strokeWidth = 1.2,
      );
      canvas.drawCircle(sel, 6, Paint()..color = lineColor);
      canvas.drawCircle(sel, 3, Paint()..color = surfaceColor);
    }
  }

  @override
  bool shouldRepaint(covariant _AreaChartPainter old) =>
      old.progress != progress ||
      old.selectedIndex != selectedIndex ||
      old.points != points;
}

/// Animated Income vs Expense dual-line area trend comparison chart with tap inspection.
class IncomeExpenseBarChart extends StatefulWidget {
  final List<DailySpendPoint> points;
  final double height;

  const IncomeExpenseBarChart({
    super.key,
    required this.points,
    this.height = 175,
  });

  @override
  State<IncomeExpenseBarChart> createState() => _IncomeExpenseBarChartState();
}

class _IncomeExpenseBarChartState extends State<IncomeExpenseBarChart> {
  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height.h,
        child: Center(
          child: appTextView(
            'No activity for this window',
            fontSize: 12.sp,
            color: AppColor.secondaryText(context),
          ),
        ),
      );
    }

    final disableAnim = MediaQuery.disableAnimationsOf(context);
    final selectedIdx =
        _selectedIndex != null && _selectedIndex! < widget.points.length
        ? _selectedIndex!
        : widget.points.length - 1;
    final activePoint = widget.points[selectedIdx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: appTextView(
                '${activePoint.label} • ${CommonMethods.formatDate(activePoint.date)}',
                fontSize: 11.5.sp,
                fontWeight: FontWeight.w500,
                color: AppColor.secondaryText(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: 8.w),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                appTextView(
                  'Inc: ${CommonMethods.formatCurrency(activePoint.income, compact: true)}',
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColor.electricEmerald,
                  tabularFigures: true,
                ),
                SizedBox(width: 6.w),
                appTextView(
                  'Exp: ${CommonMethods.formatCurrency(activePoint.expense, compact: true)}',
                  fontSize: 11.sp,
                  fontWeight: FontWeight.w700,
                  color: AppColor.expenseRed,
                  tabularFigures: true,
                ),
              ],
            ),
          ],
        ),
        SizedBox(height: 6.h),
        Row(
          children: [
            _LegendDot(color: AppColor.electricEmerald, label: 'Income'),
            SizedBox(width: 14.w),
            _LegendDot(color: AppColor.expenseRed, label: 'Expenses'),
          ],
        ),
        SizedBox(height: 10.h),
        GestureDetector(
          onTapDown: (details) => _selectFromOffset(details.localPosition),
          onHorizontalDragUpdate: (details) =>
              _selectFromOffset(details.localPosition),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 680),
                curve: Curves.easeOutCubic,
                builder: (context, progress, _) {
                  return CustomPaint(
                    size: Size(constraints.maxWidth, widget.height.h),
                    painter: _IncomeExpenseAreaChartPainter(
                      points: widget.points,
                      progress: progress,
                      selectedIndex: selectedIdx,
                      gridColor: AppColor.divider(context),
                      surfaceColor: AppColor.surface(context),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SizedBox(height: 8.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(widget.points.length, (i) {
            final isSel = i == selectedIdx;
            return appTextView(
              widget.points[i].label,
              fontSize: 10.sp,
              fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
              color: isSel
                  ? AppColor.primaryText(context)
                  : AppColor.secondaryText(context),
            );
          }),
        ),
      ],
    );
  }

  void _selectFromOffset(Offset pos) {
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || widget.points.length <= 1) return;
    final width = renderBox.size.width;
    if (width <= 0) return;
    final step = width / (widget.points.length - 1);
    final idx = (pos.dx / step).round().clamp(0, widget.points.length - 1);
    if (_selectedIndex != idx) {
      setState(() => _selectedIndex = idx);
    }
  }
}

class _IncomeExpenseAreaChartPainter extends CustomPainter {
  final List<DailySpendPoint> points;
  final double progress;
  final int selectedIndex;
  final Color gridColor;
  final Color surfaceColor;

  _IncomeExpenseAreaChartPainter({
    required this.points,
    required this.progress,
    required this.selectedIndex,
    required this.gridColor,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final maxVal = points.fold<double>(
      100,
      (prev, e) => math.max(prev, math.max(e.income, e.expense)),
    );
    final topPad = 14.0;
    final bottomPad = 12.0;
    final chartHeight = size.height - topPad - bottomPad;

    // Subtle horizontal grid lines
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (int g = 0; g < 3; g++) {
      final y = topPad + (chartHeight / 2) * g;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final incomeCoords = <Offset>[];
    final expenseCoords = <Offset>[];
    final stepX = points.length > 1 ? size.width / (points.length - 1) : 0.0;

    for (int i = 0; i < points.length; i++) {
      final x = points.length == 1 ? size.width / 2 : i * stepX;
      
      final incRatio = (points[i].income / maxVal).clamp(0.0, 1.0);
      final incY = (topPad + chartHeight) - (incRatio * chartHeight * progress);
      incomeCoords.add(Offset(x, incY));

      final expRatio = (points[i].expense / maxVal).clamp(0.0, 1.0);
      final expY = (topPad + chartHeight) - (expRatio * chartHeight * progress);
      expenseCoords.add(Offset(x, expY));
    }

    if (points.length == 1) {
      canvas.drawCircle(incomeCoords.first, 5, Paint()..color = AppColor.electricEmerald);
      canvas.drawCircle(expenseCoords.first, 5, Paint()..color = AppColor.expenseRed);
      return;
    }

    // Draw Income Area & Line
    _drawAreaAndLine(canvas, size, incomeCoords, AppColor.electricEmerald, topPad, chartHeight);
    
    // Draw Expense Area & Line
    _drawAreaAndLine(canvas, size, expenseCoords, AppColor.expenseRed, topPad, chartHeight);

    // Selected indicator vertical guideline & highlight nodes
    if (selectedIndex >= 0 && selectedIndex < incomeCoords.length) {
      final incSel = incomeCoords[selectedIndex];
      final expSel = expenseCoords[selectedIndex];

      canvas.drawLine(
        Offset(incSel.dx, topPad),
        Offset(incSel.dx, topPad + chartHeight),
        Paint()
          ..color = AppColor.electricEmerald.withValues(alpha: 0.35)
          ..strokeWidth = 1.2,
      );

      // Income node
      canvas.drawCircle(incSel, 6, Paint()..color = AppColor.electricEmerald);
      canvas.drawCircle(incSel, 3, Paint()..color = surfaceColor);

      // Expense node
      canvas.drawCircle(expSel, 6, Paint()..color = AppColor.expenseRed);
      canvas.drawCircle(expSel, 3, Paint()..color = surfaceColor);
    }
  }

  void _drawAreaAndLine(
    Canvas canvas,
    Size size,
    List<Offset> coords,
    Color color,
    double topPad,
    double chartHeight,
  ) {
    if (coords.isEmpty) return;

    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (int i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final ctrlX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(ctrlX, p0.dy, ctrlX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, topPad + chartHeight)
      ..lineTo(coords.first.dx, topPad + chartHeight)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.22),
          color.withValues(alpha: 0.01),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, size.width, chartHeight));

    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _IncomeExpenseAreaChartPainter old) =>
      old.progress != progress ||
      old.selectedIndex != selectedIndex ||
      old.points != points;
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9.w,
          height: 9.w,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        SizedBox(width: 6.w),
        appTextView(
          label,
          fontSize: 11.5.sp,
          fontWeight: FontWeight.w500,
          color: AppColor.secondaryText(context),
        ),
      ],
    );
  }
}

/// Interactive animated category-wise spending donut chart.
class CategoryDonutChart extends StatefulWidget {
  final List<CategorySpendSummary> categories;
  final double size;

  const CategoryDonutChart({
    super.key,
    required this.categories,
    this.size = 156,
  });

  @override
  State<CategoryDonutChart> createState() => _CategoryDonutChartState();
}

class _CategoryDonutChartState extends State<CategoryDonutChart> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final activeCats = widget.categories
        .where((c) => c.spentAmount > 0)
        .take(6)
        .toList();
    if (activeCats.isEmpty) {
      return SizedBox(
        height: 140.h,
        child: Center(
          child: appTextView(
            'No expenses recorded for this period yet',
            fontSize: 12.sp,
            color: AppColor.secondaryText(context),
          ),
        ),
      );
    }

    final safeIdx = _selectedIndex.clamp(0, activeCats.length - 1);
    final selected = activeCats[safeIdx];
    final disableAnim = MediaQuery.disableAnimationsOf(context);

    return Row(
      children: [
        SizedBox(
          width: widget.size.w,
          height: widget.size.w,
          child: Stack(
            alignment: Alignment.center,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: disableAnim
                    ? Duration.zero
                    : const Duration(milliseconds: 760),
                curve: Curves.easeOutCubic,
                builder: (context, progress, _) {
                  return CustomPaint(
                    size: Size(widget.size.w, widget.size.w),
                    painter: _DonutPainter(
                      items: activeCats,
                      selectedIndex: safeIdx,
                      progress: progress,
                    ),
                  );
                },
              ),
              SizedBox(
                width: (widget.size * 0.56).w,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    appTextView(
                      selected.category.name,
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w500,
                      color: AppColor.secondaryText(context),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: 2.h),
                    appTextView(
                      CommonMethods.formatCurrency(
                        selected.spentAmount,
                        compact: true,
                      ),
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w700,
                      color: AppColor.primaryText(context),
                      tabularFigures: true,
                    ),
                    appTextView(
                      '${selected.percentage.toStringAsFixed(0)}%',
                      fontSize: 11.sp,
                      fontWeight: FontWeight.w600,
                      color: CommonMethods.colorFromHex(
                        selected.category.colorHex,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: 14.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(activeCats.length, (i) {
              final item = activeCats[i];
              final color = CommonMethods.colorFromHex(item.category.colorHex);
              final isSel = i == safeIdx;
              return GestureDetector(
                onTap: () => setState(() => _selectedIndex = i),
                child: Container(
                  margin: EdgeInsets.symmetric(vertical: 3.h),
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 5.h),
                  decoration: BoxDecoration(
                    color: isSel
                        ? color.withValues(alpha: 0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8.w,
                        height: 8.w,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      SizedBox(width: 7.w),
                      Expanded(
                        child: appTextView(
                          item.category.name,
                          fontSize: 11.5.sp,
                          fontWeight: isSel ? FontWeight.w600 : FontWeight.w500,
                          color: AppColor.primaryText(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      appTextView(
                        '${item.percentage.toStringAsFixed(0)}%',
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: AppColor.secondaryText(context),
                        tabularFigures: true,
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<CategorySpendSummary> items;
  final int selectedIndex;
  final double progress;

  _DonutPainter({
    required this.items,
    required this.selectedIndex,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = items.fold<double>(0, (sum, e) => sum + e.spentAmount);
    if (total <= 0) return;

    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 12;
    double startAngle = -math.pi / 2;
    const gap = 0.045;

    for (int i = 0; i < items.length; i++) {
      final item = items[i];
      final sweep =
          ((item.spentAmount / total) * (2 * math.pi) - gap) * progress;
      if (sweep <= 0.01) continue;

      final isSel = i == selectedIndex;
      final paint = Paint()
        ..color = CommonMethods.colorFromHex(item.category.colorHex)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSel ? 22 : 16
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweep,
        false,
        paint,
      );
      startAngle += (item.spentAmount / total) * (2 * math.pi) * progress;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.progress != progress ||
      old.selectedIndex != selectedIndex ||
      old.items != items;
}
