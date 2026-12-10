
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_corners.dart';

class AppBackdrop extends StatelessWidget {
  const AppBackdrop({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppCorners.xl)),
    this.blur = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final panel = ColoredBox(
      color: blur ? surface.withAlpha(224) : surface,
      child: child,
    );

    return ClipRRect(
      borderRadius: borderRadius,
      child: blur
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: AppCorners.lg,
                sigmaY: AppCorners.lg,
              ),
              child: panel,
            )
          : panel,
    );
  }
}
