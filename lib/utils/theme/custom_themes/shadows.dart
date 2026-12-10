import 'package:flutter/material.dart';

import '../tokens/app_insets.dart';
import '../tokens/app_palette.dart';

class TShadowStyle {
  TShadowStyle._();

  static final verticalProductShadow = product(Brightness.light);
  static final horizontalProductShadow = verticalProductShadow;

  static BoxShadow product(Brightness brightness) {
    const insets = AppInsets();
    return BoxShadow(
      color: brightness == Brightness.dark
          ? AppPalette.darkProductShadow
          : AppPalette.lightProductShadow,
      blurRadius: insets.lg,
      offset: Offset(0, insets.xs),
    );
  }
}
