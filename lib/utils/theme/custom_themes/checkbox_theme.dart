import 'package:flutter/material.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_corners.dart';

class TCheckBoxTheme {
  TCheckBoxTheme._();

  static CheckboxThemeData get lightCheckBoxTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static CheckboxThemeData get darkCheckBoxTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static CheckboxThemeData fromScheme(ColorScheme colors) {
    return CheckboxThemeData(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppCorners.sm)),
      ),
      side: BorderSide(color: colors.outline),
      checkColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return colors.onPrimary;
      }),
      fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) return null;
        if (states.contains(WidgetState.selected)) return colors.primary;
        return null;
      }),
    );
  }
}
