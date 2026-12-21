import 'package:material_ui/material_ui.dart';

/// Mandatory reusable text widget across the entire SpendTrack application.
/// Raw Flutter `Text(...)` widgets must not be used directly outside this file.
Widget appTextView(
  String text, {
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  TextAlign? textAlign,
  int? maxLines,
  TextOverflow? overflow,
  double? height,
  double? letterSpacing,
  bool tabularFigures = false,
  TextDecoration? decoration,
  FontStyle? fontStyle,
}) {
  return Text(
    text,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    style: TextStyle(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      fontStyle: fontStyle,
      fontFeatures: tabularFigures
          ? const [FontFeature.tabularFigures()]
          : null,
    ),
  );
}
