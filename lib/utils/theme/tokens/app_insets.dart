
import 'package:flutter/material.dart';

@immutable
class AppInsets {
  const AppInsets({this.scale = 1}) : assert(scale > 0);

  factory AppInsets.of(BuildContext context) {
    final shortestSide = MediaQuery.sizeOf(context).shortestSide;
    if (shortestSide >= 1000) return const AppInsets(scale: 1.2);
    if (shortestSide >= 800) return const AppInsets(scale: 1.1);
    return const AppInsets();
  }

  final double scale;
  static const double unit = 4;
  static const double minTouchTarget = unit * 12;

  double get xs => unit * scale;
  double get sm => unit * 2 * scale;
  double get md => unit * 3 * scale;
  double get lg => unit * 4 * scale;
  double get xl => unit * 6 * scale;
  double get xxl => unit * 8 * scale;
}
