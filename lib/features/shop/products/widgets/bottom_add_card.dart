import 'package:online_shop/utils/formatters/vnd.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_controller.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/features/shop/screens/wishlists/controller/whishlist_controller.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/helpers/helper_function.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';

class TBottomAddCart extends StatefulWidget {
  final String productID;
  final String productName;
  final String productImage;
  final String productPrice;
  final bool isAvailable;
  final ProductModel productModel;
  final Map<String, String>? variationAttributes;
  final int? stock;
  final bool isVariation;

  const TBottomAddCart({
    super.key,
    required this.productID,
    required this.productName,
    required this.productImage,
    required this.productPrice,
    required this.isAvailable,
    this.variationAttributes,
    required this.productModel,
    required this.stock,
    required this.isVariation,
  });

  @override
  State<TBottomAddCart> createState() => _TBottomAddCartState();
}

class _TBottomAddCartState extends State<TBottomAddCart> {
  bool? _isAvailable;
  int qty = 1;

  @override
  void initState() {
    super.initState();
    _isAvailable = widget.isAvailable;
    qty = 1;
  }

  @override
  void didUpdateWidget(covariant TBottomAddCart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.productID != widget.productID ||
        oldWidget.isVariation != widget.isVariation) {
      qty = 1;
    } else {
      final maxStock = widget.stock ?? 0;
      if (maxStock > 0 && qty > maxStock) {
        qty = maxStock;
      }
    }
    if (oldWidget.isAvailable != widget.isAvailable) {
      setState(() {
        _isAvailable = widget.isAvailable;
      });
    }
  }

  void incrementQty() {
    if (qty < (widget.stock ?? 0)) {
      setState(() {
        qty++;
      });
    }
  }

  void decrementQty() {
    if (qty > 1) {
      setState(() {
        qty--;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunction.isDarkMode(context);
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(TSizes.cardRadiusLg),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(TSizes.md),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: TSizes.md,
            runSpacing: TSizes.sm,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton.outlined(
                    tooltip: 'Giảm số lượng',
                    onPressed: qty > 1 ? decrementQty : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: TSizes.sm),
                    child: Text(
                      '$qty',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: 'Tăng số lượng',
                    onPressed: qty < (widget.stock ?? 0) ? incrementQty : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              if (_isAvailable!)
                TAddToCart(widget: widget, dark: dark, qty: qty)
              else
                TAddToWishlist(widget: widget, dark: dark),
            ],
          ),
        ),
      ),
    );
  }
}

class TAddToWishlist extends StatelessWidget {
  const TAddToWishlist({super.key, required this.widget, required this.dark});

  final TBottomAddCart widget;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final controller =
        Get.isRegistered<WishlistController>()
            ? Get.find<WishlistController>()
            : Get.put(WishlistController());
    final productId = widget.productModel.id ?? widget.productID;

    return Obx(() {
      final inWishlist = controller.isInWishlist(productId);
      return FilledButton.icon(
        onPressed: () {
          if (inWishlist) {
            controller.removeFromWishlist(productId);
            Get.snackbar(
              'Đã xóa khỏi yêu thích',
              'Đã bỏ ${widget.productName} khỏi danh sách yêu thích.',
            );
          } else {
            controller.addToWishlist(widget.productModel);
            Get.snackbar(
              'Đã thêm vào yêu thích',
              'Đã thêm ${widget.productName} vào danh sách yêu thích.',
              backgroundColor: TColors.primary,
              colorText: Colors.white,
            );
          }
        },
        icon: Icon(
          inWishlist ? Icons.favorite : Icons.favorite_border,
          size: TSizes.iconMd,
        ),
        label: Text(inWishlist ? 'Đã yêu thích' : 'Yêu thích'),
      );
    });
  }
}

class TAddToCart extends StatefulWidget {
  const TAddToCart({
    super.key,
    required this.widget,
    required this.dark,
    required this.qty,
  });

  final TBottomAddCart widget;
  final bool dark;
  final int qty;

  @override
  State<TAddToCart> createState() => _TAddToCartState();
}

class _TAddToCartState extends State<TAddToCart> {
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final cart =
        Get.isRegistered<CartController>()
            ? Get.find<CartController>()
            : Get.put(CartController());
    final parent = widget.widget;

    return FilledButton.icon(
      onPressed:
          _adding
              ? null
              : () async {
                setState(() => _adding = true);
                try {
                  final added = await cart.addToCart(
                    CartItem(
                      id: parent.productModel.id ?? parent.productID,
                      variationID: parent.isVariation ? parent.productID : null,
                      title: parent.productName,
                      image: parent.productImage,
                      quantity: widget.qty,
                      price: readVnd(parent.productPrice) ?? 0,
                      variationAttributes:
                          parent.isVariation
                              ? (parent.variationAttributes ?? {})
                              : {},
                    ),
                  );

                  if (added) {
                    Get.snackbar('Giỏ hàng', 'Đã thêm sản phẩm vào giỏ.');
                  }
                } finally {
                  if (mounted) setState(() => _adding = false);
                }
              },
      icon: const Icon(Icons.shopping_cart_outlined, size: TSizes.iconMd),
      label: Text(_adding ? 'Đang thêm...' : 'Thêm vào giỏ'),
    );
  }
}
