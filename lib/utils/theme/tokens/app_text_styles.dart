
import 'package:flutter/material.dart';

class AppTextStyles {
  AppTextStyles._();

  static const bodyFamily = 'Raleway';
  static const displayFamily = 'YesevaOne';

  static const body = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
  );
  static const display = TextStyle(
    fontFamily: displayFamily,
    fontSize: 32,
    height: 1.25,
    fontWeight: FontWeight.w400,
  );

  static final sectionTitle = display.copyWith(fontSize: 24);
  static final title = body.copyWith(fontSize: 16, fontWeight: FontWeight.w700);
  static final button = title;
  static final price = title.copyWith(fontWeight: FontWeight.w800);
  static final total = sectionTitle;
  static final label = body.copyWith(fontSize: 12, fontWeight: FontWeight.w700);

  static TextTheme material(ColorScheme colors) => TextTheme(
    displayLarge: display.copyWith(fontSize: 48, color: colors.onSurface),
    displayMedium: display.copyWith(fontSize: 40, color: colors.onSurface),
    displaySmall: display.copyWith(color: colors.onSurface),
    headlineLarge: display.copyWith(color: colors.onSurface),
    headlineMedium: sectionTitle.copyWith(color: colors.onSurface),
    headlineSmall: title.copyWith(fontSize: 18, color: colors.onSurface),
    titleLarge: title.copyWith(color: colors.onSurface),
    titleMedium: title.copyWith(
      fontWeight: FontWeight.w500,
      color: colors.onSurface,
    ),
    titleSmall: body.copyWith(color: colors.onSurface),
    bodyLarge: body.copyWith(fontSize: 16, color: colors.onSurface),
    bodyMedium: body.copyWith(color: colors.onSurface),
    bodySmall: body.copyWith(fontSize: 12, color: colors.onSurfaceVariant),
    labelLarge: button.copyWith(color: colors.onSurface),
    labelMedium: label.copyWith(color: colors.onSurfaceVariant),
    labelSmall: label.copyWith(fontSize: 11, color: colors.onSurfaceVariant),
  );
}
