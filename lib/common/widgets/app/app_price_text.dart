
import 'package:flutter/material.dart';

import '../../../utils/theme/tokens/app_palette.dart';
import '../../../utils/theme/tokens/app_text_styles.dart';

enum AppPriceRole { regular, discount, previous, total }

class AppPriceText extends StatelessWidget {
  const AppPriceText(
    this.amount, {
    super.key,
    this.role = AppPriceRole.regular,
  });

  final int amount;
  final AppPriceRole role;

  static String formatVnd(int amount) {
    final value = amount.toString();
    final start = value.startsWith('-') ? 1 : 0;
    final formatted = StringBuffer(start == 1 ? '-' : '');
    for (var index = start; index < value.length; index++) {
      if (index > start && (value.length - index) % 3 == 0) {
        formatted.write('.');
      }
      formatted.write(value[index]);
    }
    return '${formatted.toString()} ₫';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = switch (role) {
      AppPriceRole.regular => AppTextStyles.price.copyWith(
        color: AppPalette.price(colors.brightness),
      ),
      AppPriceRole.discount => AppTextStyles.price.copyWith(
        color: AppPalette.discount(colors.brightness),
      ),
      AppPriceRole.previous => AppTextStyles.body.copyWith(
        color: colors.onSurfaceVariant,
        decoration: TextDecoration.lineThrough,
      ),
      AppPriceRole.total => AppTextStyles.total.copyWith(
        color: colors.onSurface,
      ),
    };

    return Text(formatVnd(amount), style: style);
  }
}
