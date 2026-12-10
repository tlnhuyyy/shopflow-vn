import 'package:flutter/material.dart';

class GridViewLayout extends StatelessWidget {
  const GridViewLayout({
    super.key,
    required this.itemCount,
    this.mainAxisExtent = 340,
    required this.itemBuilder,
    this.shrinkWrap = true,
  });

  final int itemCount;
  final double? mainAxisExtent;
  final bool shrinkWrap;
  final Widget? Function(BuildContext, int) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);
    final extent = (mainAxisExtent ?? 340) * textScale;
    return GridView.builder(
      itemCount: itemCount,
      shrinkWrap: shrinkWrap,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 1,
        mainAxisSpacing: 16,
        mainAxisExtent: extent,
      ),
      itemBuilder: itemBuilder,
    );
  }
}

