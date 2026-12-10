import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_corners.dart';
import '../../../utils/theme/tokens/app_insets.dart';

class AppScene extends StatelessWidget {
  const AppScene({
    super.key,
    required this.title,
    required this.image,
    this.heroTag,
  });

  final String title;
  final String image;
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final position = reduceMotion ? null : Scrollable.maybeOf(context)?.position;
    final insets = AppInsets.of(context);
    const travel = 24.0;
    Widget art = Image.asset(
      image,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    );
    final tag = heroTag;
    if (tag != null && !reduceMotion) {
      art = Hero(tag: tag, child: art);
    }
    if (position != null && tag == null) {
      art = AnimatedBuilder(
        animation: position,
        child: art,
        builder: (context, child) {
          final pixels = position.hasPixels ? position.pixels : 0.0;
          return Transform.translate(
            offset: Offset(0, (pixels * 0.24).clamp(0.0, travel).toDouble()),
            child: child,
          );
        },
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppCorners.xl),
      child: Stack(
        children: [
          Positioned.fill(top: -travel, child: art),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withAlpha(55),
                    Colors.black.withAlpha(210),
                  ],
                ),
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 132),
            child: Container(
              width: double.infinity,
              alignment: Alignment.bottomLeft,
              padding: EdgeInsets.all(insets.lg),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
