import 'package:flutter/material.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_corners.dart';
import '../tokens/app_insets.dart';
import '../tokens/app_text_styles.dart';

class TTextFormFieldTheme {
  TTextFormFieldTheme._();

  static InputDecorationTheme get lightInputDecorationTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static InputDecorationTheme get darkInputDecorationTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static InputDecorationTheme fromScheme(ColorScheme colors) {
    const insets = AppInsets();
    OutlineInputBorder border(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppCorners.lg),
          borderSide: BorderSide(color: color, width: width),
        );

    // Dùng `InputDecorationTheme` để tương thích với SDK của dự án.
    return InputDecorationTheme(
      errorMaxLines: 3,
      prefixIconColor: colors.onSurfaceVariant,
      suffixIconColor: colors.onSurfaceVariant,
      labelStyle: AppTextStyles.body.copyWith(color: colors.onSurfaceVariant),
      hintStyle: AppTextStyles.body.copyWith(color: colors.onSurfaceVariant),
      errorStyle: AppTextStyles.label.copyWith(color: colors.error),
      contentPadding: EdgeInsets.symmetric(horizontal: insets.lg, vertical: insets.md),
      border: border(colors.outline),
      enabledBorder: border(colors.outline),
      disabledBorder: border(colors.outlineVariant),
      focusedBorder: border(colors.primary, width: 2),
      errorBorder: border(colors.error),
      focusedErrorBorder: border(colors.error, width: 2),
    );
  }
}
