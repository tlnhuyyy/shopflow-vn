import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_product_card.dart';
import 'package:online_shop/common/widgets/app/app_shop_card.dart';
import 'package:online_shop/features/shop/products/product_detail.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_controller.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';

class CatalogProductTile extends StatelessWidget {
  const CatalogProductTile({
    super.key,
    required this.product,
    this.compact = false,
    this.unavailableAction,
  });

  final ProductModel product;
  final bool compact;
  final Widget? unavailableAction;

  @override
  Widget build(BuildContext context) {
    // Bố cục `compact` dành cho Tìm kiếm và vẫn cho bật yêu thích khi hết hàng.
    if (!compact) return AppShopCard(product: product);
    final pricing = ShopPrice.of(product);
    final variation = pricing.variation;
    final original = pricing.original;
    final price = pricing.price;
    final variations = product.variation ?? const [];
    final inStock = variations.isNotEmpty
        ? variations.any((v) => v.stock > 0)
        : (product.stock ?? 0) > 0;
    final id = product.id;
    final title = product.title ?? '';
    final canAdd = id != null && id.isNotEmpty &&
        variations.isEmpty && (!compact || inStock);
    final action = canAdd
        ? IconButton(
            tooltip: 'Thêm vào giỏ hàng',
            icon: const Icon(Icons.add_shopping_cart_outlined),
            onPressed: () async {
              final added = await Get.find<CartController>().addToCart(CartItem(
                id: id,
                title: title,
                image: product.thumbnail ?? '',
                quantity: 1,
                price: price,
                variationID: variation?.id,
                variationAttributes: variation?.attributesValues ?? {},
              ));
              if (!added || !context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Đã thêm vào giỏ hàng')),
              );
            },
          )
        : !inStock ? unavailableAction : null;

    return AppProductCard(
      title: title,
      imageUrl: product.thumbnail ?? '',
      price: price,
      originalPrice: original,
      layout: compact ? AppProductCardLayout.horizontal : AppProductCardLayout.vertical,
      titleOverImage: !compact,
      action: action,
      onTap: id == null || id.isEmpty
          ? null
          : () => Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => ProductDetailScreen(productModel: product),
              )),
    );
  }
}
