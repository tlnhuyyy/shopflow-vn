
import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_corners.dart';
import '../../../utils/theme/tokens/app_insets.dart';
import '../../../utils/theme/tokens/app_palette.dart';
import '../../../utils/theme/tokens/app_text_styles.dart';

class AppStatusChip extends StatelessWidget {
  const AppStatusChip({super.key, required this.status, this.paymentMethod});

  final AppOrderStatus status;
  final String? paymentMethod;

  @override
  Widget build(BuildContext context) {
    final colors = AppPalette.status(status, Theme.of(context).brightness);
    final insets = AppInsets.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(AppCorners.md),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: insets.md, vertical: insets.xs),
        child: Text(
          status.code == 'pending_payment' && paymentMethod == 'cod' ? 'Chờ xác nhận' : status.label,
          style: AppTextStyles.label.copyWith(color: colors.foreground),
        ),
      ),
    );
  }
}
