
import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_insets.dart';
import 'gradient_container.dart';

/// Phủ hiệu ứng mờ ở đầu mút theo [direction] và vẫn cho thao tác cuộn.
class AppListEndFade extends StatelessWidget {
  const AppListEndFade({
    super.key,
    required this.child,
    this.direction = AxisDirection.down,
    this.backgroundColor,
    this.visible = true,
  });

  final Widget child;
  final AxisDirection direction;
  final Color? backgroundColor;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    if (!visible) return child;

    final end = switch (direction) {
      AxisDirection.up => Alignment.topCenter,
      AxisDirection.down => Alignment.bottomCenter,
      AxisDirection.left => Alignment.centerLeft,
      AxisDirection.right => Alignment.centerRight,
    };
    final vertical =
        direction == AxisDirection.up || direction == AxisDirection.down;
    final extent = AppInsets.of(context).xxl;
    final color = backgroundColor ?? Theme.of(context).scaffoldBackgroundColor;

    return Stack(
      children: [
        child,
        Positioned(
          top: direction == AxisDirection.down ? null : 0,
          bottom: direction == AxisDirection.up ? null : 0,
          left: direction == AxisDirection.right ? null : 0,
          right: direction == AxisDirection.left ? null : 0,
          child: GradientContainer(
            [color.withAlpha(0), color],
            null,
            begin: Alignment(-end.x, -end.y),
            end: end,
            height: vertical ? extent : null,
            width: vertical ? null : extent,
          ),
        ),
      ],
    );
  }
}
