import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/utils/theme/tokens/app_corners.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';

class TCartItem extends StatelessWidget {
  const TCartItem({super.key, required this.product, this.onRemove});

  final CartItem product;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    final theme = Theme.of(context);
    final placeholder = Icon(
      Icons.image_outlined,
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Row(
      spacing: insets.md,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppCorners.md),
          child: ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest,
            child: SizedBox.square(
              dimension: insets.xxl * 2,
              child:
                  product.image.isEmpty
                      ? placeholder
                      : CachedNetworkImage(
                        imageUrl: product.image,
                        fit: BoxFit.contain,
                        errorWidget: (_, __, ___) => placeholder,
                      ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            spacing: insets.xs,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(product.title, style: theme.textTheme.titleLarge),
              if (onRemove != null)
                Wrap(
                  spacing: insets.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${product.quantity} ×'),
                    AppPriceText(product.price),
                  ],
                )
              else ...[
                Text('Số lượng ${product.quantity}'),
                AppPriceText(product.price * product.quantity),
              ],
              if (product.variationAttributes.isNotEmpty)
                Text(
                  product.variationAttributes.entries
                      .map((entry) => '${entry.key} ${entry.value}')
                      .join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
        if (onRemove != null)
          IconButton(
            tooltip: 'Xóa sản phẩm',
            icon: const Icon(Icons.delete_outline),
            onPressed: onRemove,
          ),
      ],
    );
  }
}
