
import 'package:flutter/material.dart';

import '../constants/colors.dart';
import 'custom_themes/app_bar_theme.dart';
import 'custom_themes/bottom_sheet_theme.dart';
import 'custom_themes/checkbox_theme.dart';
import 'custom_themes/chip_theme.dart';
import 'custom_themes/elevated_button_theme.dart';
import 'custom_themes/outlined_button_theme.dart';
import 'custom_themes/text_field_theme.dart';
import 'custom_themes/text_theme.dart';
import 'tokens/app_insets.dart';
import 'tokens/app_palette.dart';
import 'tokens/app_text_styles.dart';

class TAppTheme {
  TAppTheme._();

  static ThemeData get lightTheme => _themes.light;
  static ThemeData get darkTheme => _themes.dark;

  static ({Color seed, ThemeData light, ThemeData dark})? _cachedThemes;

  static ({Color seed, ThemeData light, ThemeData dark}) get _themes {
    final seed = TColors.primary;
    final cached = _cachedThemes;
    if (cached != null && cached.seed == seed) return cached;
    final themes = (
      seed: seed,
      light: _build(AppPalette.scheme(seed, Brightness.light)),
      dark: _build(AppPalette.scheme(seed, Brightness.dark)),
    );
    _cachedThemes = themes;
    return themes;
  }

  static ThemeData _build(ColorScheme colors) => ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    primaryColor: colors.primary,
    fontFamily: AppTextStyles.bodyFamily,
    scaffoldBackgroundColor: colors.surface,
    textTheme: TTextTheme.fromScheme(colors),
    appBarTheme: TAppBarTheme.fromScheme(colors),
    bottomSheetTheme: TBottomSheetTheme.fromScheme(colors),
    checkboxTheme: TCheckBoxTheme.fromScheme(colors),
    chipTheme: TChipTheme.fromScheme(colors),
    elevatedButtonTheme: TElevatedButtonTheme.fromScheme(colors),
    outlinedButtonTheme: TOutlineButtonTheme.fromScheme(colors),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, AppInsets.minTouchTarget),
        textStyle: AppTextStyles.button,
      ),
    ),
    inputDecorationTheme: TTextFormFieldTheme.fromScheme(colors),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.primary,
      selectionColor: colors.primaryContainer,
      selectionHandleColor: colors.primary,
    ),
  );
}
