
import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_insets.dart';
import 'app_button.dart';

class AppSectionHeading extends StatelessWidget {
  const AppSectionHeading({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  })  : _shop = false,
        assert((actionLabel == null) == (onAction == null));

  /// Dùng tiêu đề gọn ở Trang chủ và Cửa hàng để ảnh sản phẩm nổi bật hơn.
  const AppSectionHeading.shop({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  })  : _shop = true,
        assert((actionLabel == null) == (onAction == null));

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool _shop;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    final theme = Theme.of(context);
    final style = _shop
        ? theme.textTheme.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w800)
        : theme.textTheme.headlineMedium;
    final heading = Semantics(
      header: true,
      child: Text(title, style: style),
    );
    if (label == null) return heading;

    return Row(
      children: [
        Expanded(child: heading),
        SizedBox(width: AppInsets.of(context).sm),
        Flexible(
          child: AppButton(
            label: label,
            onPressed: onAction,
            variant: AppButtonVariant.text,
          ),
        ),
      ],
    );
  }
}
