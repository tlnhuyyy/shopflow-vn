
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../utils/theme/tokens/app_corners.dart';
import '../../../utils/theme/tokens/app_times.dart';

class AppShimmerBox extends StatelessWidget {
  const AppShimmerBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(AppCorners.md)),
  });

  final double? width;
  final double? height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final box = SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: ColoredBox(color: colors.surfaceContainerHighest),
      ),
    );
    if (MediaQuery.disableAnimationsOf(context)) return box;

    return box
        .animate(onPlay: (controller) => controller.repeat())
        .shimmer(color: colors.surfaceContainerLowest, duration: AppTimes.shimmer);
  }
}
