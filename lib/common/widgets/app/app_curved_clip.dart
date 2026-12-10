
import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_corners.dart';

class AppCurvedClip extends StatelessWidget {
  const AppCurvedClip({
    super.key,
    required this.child,
    this.depth = AppCorners.xl,
  }) : assert(depth >= 0);

  final Widget child;
  final double depth;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: _BottomArcClipper(depth),
    child: child,
  );
}

class _BottomArcClipper extends CustomClipper<Path> {
  const _BottomArcClipper(this.depth);

  final double depth;

  @override
  Path getClip(Size size) {
    final inset = depth.clamp(0.0, size.height / 2).toDouble();
    final edge = size.height - inset;
    return Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width, edge)
      ..quadraticBezierTo(size.width / 2, size.height + inset, 0, edge)
      ..close();
  }

  @override
  bool shouldReclip(_BottomArcClipper oldClipper) => depth != oldClipper.depth;
}
