import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/utils/theme/tokens/app_corners.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_palette.dart';

/// Vuốt sang trái để yêu cầu xác nhận xóa món.
class CartLine extends StatelessWidget {
  const CartLine({
    super.key,
    required this.item,
    required this.onSelected,
    required this.onQuantity,
    required this.onRemove,
  });

  final CartItem item;
  final ValueChanged<bool> onSelected;
  final ValueChanged<int> onQuantity;
  final VoidCallback onRemove;

  Future<bool> _confirmRemove(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Xoá sản phẩm?'),
            content: Text('Bỏ "${item.title}" khỏi giỏ hàng.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Không'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Xoá'),
              ),
            ],
          ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    final accent = AppPalette.discount(colors.brightness);
    final original = item.originalPrice;
    final hasDiscount = original != null && original > item.price;
    final stock = item.stock;
    final outOfStock = stock != null && stock <= 0;
    final enabled = item.available && !outOfStock;
    final variant = item.variationAttributes.values.join(', ');

    final line = Padding(
      padding: EdgeInsets.fromLTRB(insets.xs, insets.md, insets.md, insets.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Checkbox(
              value: enabled && item.selected,
              onChanged: enabled ? (value) => onSelected(value ?? false) : null,
            ),
          ),
          Opacity(
            opacity: enabled ? 1 : 0.45,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppCorners.sm),
              child: Container(
                width: 84,
                height: 84,
                color: colors.surfaceContainerHighest,
                child:
                    item.image.isEmpty
                        ? Icon(
                          Icons.image_outlined,
                          color: colors.onSurfaceVariant,
                        )
                        : CachedNetworkImage(
                          imageUrl: item.image,
                          fit: BoxFit.cover,
                          errorWidget:
                              (_, __, ___) => Icon(
                                Icons.image_outlined,
                                color: colors.onSurfaceVariant,
                              ),
                        ),
              ),
            ),
          ),
          SizedBox(width: insets.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: enabled ? null : colors.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: insets.xs),
                if (variant.isNotEmpty)
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: insets.xs,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Text(
                      'Phân loại: $variant',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (!enabled)
                  Padding(
                    padding: EdgeInsets.only(top: insets.xs),
                    child: Text(
                      item.available ? 'Hết hàng' : 'Sản phẩm ngừng bán',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ),
                SizedBox(height: insets.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: insets.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (hasDiscount)
                            Text(
                              AppPriceText.formatVnd(original),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          Text(
                            AppPriceText.formatVnd(item.price),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _QuantityStepper(
                      quantity: item.quantity,
                      max: (stock ?? 999).clamp(1, 999),
                      enabled: enabled,
                      onChanged: onQuantity,
                      onRemoveRequest: () async {
                        if (await _confirmRemove(context)) onRemove();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Dismissible(
      key: ValueKey('dismiss-${item.rowId ?? item.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmRemove(context),
      onDismissed: (_) => onRemove(),
      background: Container(
        color: accent,
        alignment: Alignment.centerRight,
        padding: EdgeInsets.only(right: insets.lg),
        child: const Text(
          'Xoá',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
      child: line,
    );
  }
}

/// Bấm nút giảm khi còn một món sẽ hỏi có xóa hay không.
class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.quantity,
    required this.max,
    required this.enabled,
    required this.onChanged,
    required this.onRemoveRequest,
  });

  final int quantity;
  final int max;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final VoidCallback onRemoveRequest;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border = BorderSide(color: colors.outlineVariant);
    Widget button(IconData icon, String label, VoidCallback? onTap) =>
        Semantics(
          button: true,
          label: label,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 32,
              height: 30,
              child: Icon(
                icon,
                size: 16,
                color: onTap == null ? colors.outline : colors.onSurface,
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(border: Border.fromBorderSide(border)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            Icons.remove,
            'Giảm số lượng',
            !enabled
                ? null
                : (quantity <= 1
                    ? onRemoveRequest
                    : () => onChanged(quantity - 1)),
          ),
          Container(
            width: 40,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(left: border, right: border),
            ),
            child: Text(
              '$quantity',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          button(
            Icons.add,
            'Tăng số lượng',
            !enabled || quantity >= max ? null : () => onChanged(quantity + 1),
          ),
        ],
      ),
    );
  }
}
