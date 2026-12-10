import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/navigation_menu.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_palette.dart';

import '../checkout/checkout.dart';
import 'controller/cart_controller.dart';
import 'controller/cart_item_model.dart';
import 'widgets/cart_line.dart';

/// Chỉ những món được tích (`cart_items.selected`) mới vào đơn.
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = Get.find<CartController>();
    final insets = AppInsets.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerLow,
      appBar: AppBar(
        title: Obx(() => Text('Giỏ hàng (${cart.cartItems.length})')),
      ),
      body: Obx(() {
        final items = cart.cartItems.toList();
        return RefreshIndicator(
          onRefresh: cart.refresh,
          child: ListView(
            padding: EdgeInsets.symmetric(vertical: insets.sm),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (cart.loadError.value case final message?)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: insets.md),
                  child: AppPanel(
                    children: [
                      Text(message),
                      AppButton(
                        label: 'Thử lại',
                        variant: AppButtonVariant.secondary,
                        onPressed: cart.refresh,
                      ),
                    ],
                  ),
                ),
              if (cart.legacyItemsPending.value)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: insets.md),
                  child: const AppPanel(
                    children: [
                      Text(
                        'Một số sản phẩm trong giỏ cũ chưa đồng bộ. Dữ liệu cũ vẫn được giữ trên máy.',
                      ),
                    ],
                  ),
                ),
              if (items.isEmpty && cart.loadError.value == null)
                const _EmptyCart()
              else if (items.isNotEmpty) ...[
                _CartItemsGroup(cart: cart, items: items),
                SizedBox(height: insets.sm),
                const _VoucherHint(),
              ],
            ],
          ),
        );
      }),
      bottomNavigationBar: Obx(() {
        // Đọc các giá trị trong Obx để tổng tiền cập nhật ngay khi chọn món hoặc đổi số lượng.
        final items = cart.cartItems.toList();
        final hasError = cart.loadError.value != null;
        if (items.isEmpty) return const SizedBox.shrink();
        return _CheckoutBar(cart: cart, hasError: hasError);
      }),
    );
  }
}

class _CartItemsGroup extends StatelessWidget {
  const _CartItemsGroup({required this.cart, required this.items});

  final CartController cart;
  final List<CartItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    return Material(
      color: colors.surface,
      child: Column(
        children: [
          for (final item in items) ...[
            CartLine(
              key: ValueKey(item.rowId ?? '${item.id}-${item.variationID}'),
              item: item,
              onSelected: (value) => cart.setSelected(item, value),
              onQuantity: (quantity) => cart.changeQuantity(item, quantity),
              onRemove: () => cart.removeFromCart(item.id, rowId: item.rowId),
            ),
            if (item != items.last)
              Divider(height: 1, indent: insets.xxl * 1.5),
          ],
        ],
      ),
    );
  }
}

class _VoucherHint extends StatelessWidget {
  const _VoucherHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    final accent = AppPalette.discount(colors.brightness);
    return Material(
      color: colors.surface,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: insets.md,
          vertical: insets.md,
        ),
        child: Row(
          children: [
            Icon(Icons.confirmation_number_outlined, color: accent),
            SizedBox(width: insets.sm),
            Text('Mã giảm giá', style: theme.textTheme.bodyMedium),
            SizedBox(width: insets.sm),
            Expanded(
              child: Text(
                'Có FREESHIP + 3 mã, chọn ở bước đặt hàng',
                textAlign: TextAlign.end,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final insets = AppInsets.of(context);
    return Padding(
      padding: EdgeInsets.only(
        top: insets.xxl * 2,
        left: insets.xl,
        right: insets.xl,
      ),
      child: Column(
        children: [
          Icon(
            Icons.shopping_cart_outlined,
            size: 72,
            color: theme.colorScheme.outline,
          ),
          SizedBox(height: insets.md),
          Text(
            'Giỏ hàng của bạn còn trống',
            style: theme.textTheme.titleMedium,
          ),
          SizedBox(height: insets.lg),
          AppButton(
            label: 'Mua sắm ngay',
            onPressed: () {
              if (Get.isRegistered<NaviagtionController>()) {
                Get.find<NaviagtionController>().selectedIndex.value = 1;
              }
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
          ),
        ],
      ),
    );
  }
}

class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({required this.cart, required this.hasError});

  final CartController cart;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    final accent = AppPalette.discount(colors.brightness);
    final count = cart.selectedQuantity;
    final savings = cart.savings;
    final canBuy = cart.selectedItems.isNotEmpty && !hasError;
    return Material(
      color: colors.surface,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: IntrinsicHeight(
            child: Row(
              children: [
                InkWell(
                  onTap: () => cart.setAllSelected(!cart.allSelected),
                  child: Row(
                    children: [
                      Checkbox(
                        value: cart.allSelected,
                        onChanged:
                            (value) => cart.setAllSelected(value ?? false),
                      ),
                      Text('Tất cả', style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: insets.sm,
                      vertical: insets.xs,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Tổng ',
                                  style: theme.textTheme.bodyMedium,
                                ),
                                TextSpan(
                                  text: AppPriceText.formatVnd(cart.subTotal),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (savings > 0)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              'Tiết kiệm ${AppPriceText.formatVnd(savings)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: accent,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      shape: const RoundedRectangleBorder(),
                      padding: EdgeInsets.symmetric(horizontal: insets.lg),
                    ),
                    onPressed:
                        canBuy
                            ? () => Get.to(() => const CheckoutScreen())
                            : null,
                    child: Text('Mua hàng ($count)'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
