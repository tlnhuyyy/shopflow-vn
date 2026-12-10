import 'package:flutter/material.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_corners.dart';
import '../tokens/app_insets.dart';
import '../tokens/app_text_styles.dart';

class TElevatedButtonTheme {
  TElevatedButtonTheme._();

  static ElevatedButtonThemeData get lightElevatedButtonTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static ElevatedButtonThemeData get darkElevatedButtonTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static ElevatedButtonThemeData fromScheme(ColorScheme colors) {
    const insets = AppInsets();
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        foregroundColor: colors.onPrimary,
        backgroundColor: colors.primary,
        disabledForegroundColor: colors.onSurfaceVariant,
        disabledBackgroundColor: colors.surfaceContainerHighest,
        minimumSize: const Size(0, AppInsets.minTouchTarget),
        padding: EdgeInsets.symmetric(horizontal: insets.xl, vertical: insets.md),
        textStyle: AppTextStyles.button,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppCorners.lg)),
        ),
      ),
    );
  }
}
