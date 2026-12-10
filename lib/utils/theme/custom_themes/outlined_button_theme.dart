import 'package:flutter/material.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_corners.dart';
import '../tokens/app_insets.dart';
import '../tokens/app_text_styles.dart';

class TOutlineButtonTheme {
  TOutlineButtonTheme._();

  static OutlinedButtonThemeData get lightOutlineButtonTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static OutlinedButtonThemeData get darkOutlineButtonTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static OutlinedButtonThemeData fromScheme(ColorScheme colors) {
    const insets = AppInsets();
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.primary,
        disabledForegroundColor: colors.onSurfaceVariant,
        minimumSize: const Size(0, AppInsets.minTouchTarget),
        padding: EdgeInsets.symmetric(horizontal: insets.xl, vertical: insets.md),
        textStyle: AppTextStyles.button,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppCorners.lg)),
        ),
      ).copyWith(
        side: WidgetStateProperty.resolveWith<BorderSide>((states) {
          final color = states.contains(WidgetState.disabled)
              ? colors.outlineVariant
              : colors.outline;
          return BorderSide(color: color);
        }),
      ),
    );
  }
}
