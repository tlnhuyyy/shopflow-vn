
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../utils/theme/tokens/app_times.dart';

class AppTransitions {
  AppTransitions._();

  static Widget fade(BuildContext context, Widget child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return child.animate().fadeIn(duration: AppTimes.fast);
  }

  static Widget rise(
    BuildContext context,
    Widget child, {
    Duration delay = Duration.zero,
  }) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return child
        .animate(delay: delay)
        .fadeIn(duration: AppTimes.med)
        .slideY(begin: 0.08, end: 0, duration: AppTimes.med, curve: Curves.easeOut);
  }

  static Route<T> page<T>(BuildContext context, Widget page) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    final duration = disabled ? Duration.zero : AppTimes.pageTransition;
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (disabled) return child;
        final opacity = animation.drive(CurveTween(curve: Curves.easeInOut));
        return FadeTransition(opacity: opacity, child: child);
      },
    );
  }
}
