import 'package:flutter/material.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_corners.dart';
import '../tokens/app_insets.dart';

class TBottomSheetTheme {
  TBottomSheetTheme._();

  static BottomSheetThemeData get lightBottomSheetTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static BottomSheetThemeData get darkBottomSheetTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static BottomSheetThemeData fromScheme(ColorScheme colors) {
    return BottomSheetThemeData(
      showDragHandle: true,
      dragHandleColor: colors.outline,
      backgroundColor: colors.surfaceContainerLow,
      modalBackgroundColor: colors.surfaceContainerLow,
      constraints: const BoxConstraints(minWidth: double.infinity),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppCorners.xl)),
      ),
      dragHandleSize: Size(const AppInsets().xxl, const AppInsets().xs),
    );
  }
}
