import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/colors.dart';
import '../tokens/app_palette.dart';
import '../tokens/app_insets.dart';
import '../tokens/app_text_styles.dart';

class TAppBarTheme {
  TAppBarTheme._();

  static AppBarTheme get lightAppBartheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.light));
  static AppBarTheme get darkAppBartheme =>
      fromScheme(AppPalette.scheme(TColors.primary, Brightness.dark));

  static AppBarTheme fromScheme(ColorScheme colors) {
    final icons = IconThemeData(
      color: colors.onSurface,
      size: const AppInsets().xl,
    );

    // Dùng `AppBarTheme` để tương thích với SDK của dự án.
    return AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: colors.onSurface,
      iconTheme: icons,
      actionsIconTheme: icons,
      titleTextStyle: AppTextStyles.title.copyWith(color: colors.onSurface),
      systemOverlayStyle: colors.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    );
  }
}
