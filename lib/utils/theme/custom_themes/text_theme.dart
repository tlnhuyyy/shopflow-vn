import 'package:flutter/material.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_text_styles.dart';

class TTextTheme {
  TTextTheme._();

  static TextTheme get lightTextTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static TextTheme get darkTextTheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static TextTheme fromScheme(ColorScheme colors) {
    return AppTextStyles.material(colors);
  }
}
