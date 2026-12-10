import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/features/shop/screens/store/widgets/catalog_product_tile.dart';
import 'package:online_shop/features/shop/screens/wishlists/controller/whishlist_controller.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';

class TProductItemSearch extends StatelessWidget {
  const TProductItemSearch({super.key, required this.productModel});

  final ProductModel productModel;

  @override
  Widget build(BuildContext context) {
    final id = productModel.id;
    final variations = productModel.variation ?? const [];
    final inStock = variations.isNotEmpty
        ? variations.any((v) => v.stock > 0)
        : (productModel.stock ?? 0) > 0;
    return CatalogProductTile(
      product: productModel,
      compact: true,
      unavailableAction: id != null && !inStock ? _WishlistAction(productModel, id) : null,
    );
  }
}

class _WishlistAction extends StatelessWidget {
  const _WishlistAction(this.product, this.id);

  final ProductModel product;
  final String id;

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<WishlistController>()
        ? Get.find<WishlistController>()
        : Get.put(WishlistController());
    return Obx(() {
      final saved = controller.isInWishlist(id);
      return IconButton(
        tooltip: saved ? 'Xóa khỏi yêu thích' : 'Thêm vào yêu thích',
        icon: Icon(saved ? Icons.favorite : Icons.favorite_border),
        onPressed: () {
          if (saved) {
            controller.removeFromWishlist(id);
          } else {
            controller.addToWishlist(product);
          }
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(saved ? 'Đã xóa khỏi yêu thích' : 'Đã thêm vào yêu thích'),
          ));
        },
      );
    });
  }
}
