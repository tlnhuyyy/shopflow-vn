import 'package:flutter/material.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_corners.dart';
import '../tokens/app_insets.dart';
import '../tokens/app_text_styles.dart';

class TChipTheme {
  TChipTheme._();

  static ChipThemeData get lightChipTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static ChipThemeData get darkChipTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static ChipThemeData fromScheme(ColorScheme colors) {
    const insets = AppInsets();
    return ChipThemeData(
      backgroundColor: colors.surfaceContainerLow,
      disabledColor: colors.surfaceContainerHighest,
      selectedColor: colors.secondaryContainer,
      labelStyle: AppTextStyles.label.copyWith(color: colors.onSurface),
      secondaryLabelStyle:
          AppTextStyles.label.copyWith(color: colors.onSecondaryContainer),
      padding: EdgeInsets.symmetric(horizontal: insets.sm, vertical: insets.xs),
      side: BorderSide(color: colors.outlineVariant),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppCorners.md)),
      ),
      checkmarkColor: colors.onSecondaryContainer,
    );
  }
}
