import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_corners.dart';
import '../../../utils/theme/tokens/app_insets.dart';
import 'app_section_heading.dart';

class AppPanel extends StatelessWidget {
  const AppPanel({
    super.key,
    this.title,
    this.color,
    required this.children,
  });

  final String? title;
  final Color? color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final insets = AppInsets.of(context);
    final heading = title;
    return Container(
      padding: EdgeInsets.all(insets.lg),
      decoration: BoxDecoration(
        color: color ?? colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(AppCorners.xl),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: insets.sm,
        children: [
          if (heading != null) AppSectionHeading(title: heading),
          ...children,
        ],
      ),
    );
  }
}
