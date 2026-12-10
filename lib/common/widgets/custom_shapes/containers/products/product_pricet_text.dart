import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/utils/formatters/vnd.dart';

class TProductPriceText extends StatelessWidget {
  const TProductPriceText({
    super.key,
    this.currencySign = 'VND',
    required this.price,
    this.maxLines = 1,
    this.isLarge = false,
    this.lineThrough = false,
    this.color,
  });

  final String currencySign, price;
  final int maxLines;
  final bool isLarge;
  final bool lineThrough;
  final Color? color;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: AppPriceText(
      readVnd(price) ?? 0,
      role: lineThrough ? AppPriceRole.previous : isLarge ? AppPriceRole.total : AppPriceRole.regular,
    ),
  );
}
