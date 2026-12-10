
import 'package:flutter/material.dart';

/// Co giãn ô theo khoảng cách đến tâm khung cuộn gần nhất.
/// Tọa độ tính từ vị trí cuộn nhỏ nhất.
class AppScrollScale extends StatelessWidget {
  const AppScrollScale({
    super.key,
    required this.child,
    required this.itemOffset,
    required this.itemExtent,
    this.minScale = 0.94,
  }) : assert(itemExtent > 0),
       assert(minScale > 0 && minScale <= 1);

  final Widget child;
  final double itemOffset;
  final double itemExtent;
  final double minScale;

  @override
  Widget build(BuildContext context) {
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: position,
        child: child,
        builder: (context, child) {
          if (!position.hasPixels ||
              !position.hasViewportDimension ||
              position.viewportDimension <= 0) {
            return child!;
          }

          final origin =
              position.hasContentDimensions ? position.minScrollExtent : 0.0;
          final halfViewport = position.viewportDimension / 2;
          final itemCenter = itemOffset + itemExtent / 2;
          final viewCenter = position.pixels - origin + halfViewport;
          final distance = (itemCenter - viewCenter).abs();
          final progress = (distance / halfViewport).clamp(0.0, 1.0).toDouble();
          return Transform.scale(
            scale: 1 - (1 - minScale) * progress,
            child: child,
          );
        },
      ),
    );
  }
}
