
// Adapted from Wonderous (c) 2022 gskinner.com, MIT.
// See docs/design/ui_system.md for the license notice.

import 'package:flutter/material.dart';

class GradientContainer extends StatelessWidget {
  const GradientContainer(
    this.colors,
    this.stops, {
    super.key,
    this.child,
    this.width,
    this.height,
    this.alignment,
    this.begin,
    this.end,
    this.blendMode,
    this.borderRadius,
  });

  final List<Color> colors;
  final List<double>? stops;
  final double? width;
  final double? height;
  final Widget? child;
  final AlignmentGeometry? begin;
  final AlignmentGeometry? end;
  final AlignmentGeometry? alignment;
  final BlendMode? blendMode;
  final BorderRadiusGeometry? borderRadius;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: width,
      height: height,
      alignment: alignment,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: begin ?? AlignmentDirectional.centerStart,
          end: end ?? AlignmentDirectional.centerEnd,
          colors: colors,
          stops: stops,
        ),
        backgroundBlendMode: blendMode,
        borderRadius: borderRadius,
      ),
      child: child,
    ),
  );
}

class HzGradient extends GradientContainer {
  const HzGradient(
    super.colors,
    super.stops, {
    super.key,
    super.child,
    super.width,
    super.height,
    super.alignment,
    super.blendMode,
    super.borderRadius,
  });
}

class VtGradient extends GradientContainer {
  const VtGradient(
    super.colors,
    super.stops, {
    super.key,
    super.child,
    super.width,
    super.height,
    super.alignment,
    super.blendMode,
    super.borderRadius,
  }) : super(begin: Alignment.topCenter, end: Alignment.bottomCenter);
}
