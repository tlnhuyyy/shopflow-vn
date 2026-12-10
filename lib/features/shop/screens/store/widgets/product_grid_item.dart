import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_shop_card.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/rounded_container.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/tags/t_discount_tag.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/products/product_pricet_text.dart';
import 'package:online_shop/common/widgets/texts/product_title_text.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/t_rounded_image.dart';
import 'package:online_shop/features/shop/products/product_detail.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_controller.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/helpers/helper_function.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:online_shop/utils/theme/custom_themes/shadows.dart';
import 'package:get/get.dart';

class TProductGridItem extends StatefulWidget {
  const TProductGridItem({
    super.key,
    this.productModel,
  });

  final ProductModel? productModel;

  @override
  State<TProductGridItem> createState() => _TProductGridItemState();
}

class _TProductGridItemState extends State<TProductGridItem> {
  bool _addingToCart = false;

  void _openProduct(ProductModel product) {
    if (product.id?.isNotEmpty != true) return;
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => ProductDetailScreen(
        productModel: product,
        requireVariationSelection: true,
      ),
    ));
  }

  Future<void> _addToCart(ProductModel product) async {
    final id = product.id;
    if (_addingToCart || id == null || id.isEmpty) return;
    _addingToCart = true;
    try {
      final price = ShopPrice.of(product).price;
      final added = await Get.find<CartController>().addToCart(CartItem(
        id: id,
        title: product.title ?? '',
        image: product.thumbnail ?? '',
        quantity: 1,
        price: price,
        variationAttributes: const {},
      ));
      // CartController đã báo lý do thất bại nên chỉ hiện phản hồi khi thêm được.
      if (!added || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã thêm sản phẩm vào giỏ hàng.')),
      );
    } finally {
      _addingToCart = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunction.isDarkMode(context);
    final product = widget.productModel;
    if (product == null) return const SizedBox();
    final variations = product.variation ?? const [];
    final hasVariants = variations.isNotEmpty;

    final pricing = ShopPrice.of(product);
    final originalPrice = pricing.original;
    final salePrice = pricing.price;
    final hasDiscount = pricing.hasDiscount;
    final discountPercent = hasDiscount ? '-${pricing.percent}%' : '';
    final inStock = hasVariants
        ? variations.any((v) => v.stock > 0)
        : (product.stock ?? 0) > 0;
    final brandImage = (product.brand?.imageUrl ?? '').trim();
    final displayRating = product.rating ?? 0.0;

    return GestureDetector(
      onTap: () => _openProduct(product),
      child: Padding(
        padding: const EdgeInsets.only(right: 10, left: 10),
        child: Container(
          width: 200,
          padding: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            color:
                dark
                    ? Colors.white.withOpacity(0.25)
                    : Colors.white.withOpacity(0.35),
            borderRadius: BorderRadius.circular(TSizes.productImageRadius),
            border: Border.all(
              color: Colors.white.withOpacity(0.35),
              width: 1.0,
            ),
            boxShadow: [TShadowStyle.verticalProductShadow],
          ),
          child: Column(
            children: [
              TRoundedContainer(
                borderColor: Colors.transparent,
                height: 150,
                padding: const EdgeInsets.all(TSizes.sm),
                backgroundColor: Colors.transparent,
                child: Stack(
                  children: [
                    TRoundedImage(
                      imageUrl: product.thumbnail ?? '',
                      width: double.infinity,
                      height: TSizes.productItemHeight,
                      isNetworkImage: true,
                      fit: BoxFit.contain,
                      padding: const EdgeInsets.all(TSizes.sm),
                      backgroundColor:
                          dark
                              ? Colors.white.withOpacity(0.05)
                              : Colors.white.withOpacity(0.15),
                      border: Border.all(
                        color:
                            dark
                                ? Colors.white.withOpacity(0.15)
                                : Colors.grey.withOpacity(0.1),
                        width: 1,
                      ),
                      applyImageRadius: true,
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (hasDiscount)
                          TDiscountTag(discount: discountPercent),
                        if (displayRating > 4.0)
                          const Image(
                            image: AssetImage(TImages.top_rated_icon),
                            width: 40,
                            height: 40,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: TSizes.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: TProductTitleText(
                            textAlign: TextAlign.start,
                            title: product.title ?? '',
                            maxLines: 2,
                            smallSize: false,
                          ),
                        ),
                        if (hasVariants)
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Image(
                                  image: const AssetImage(
                                    TImages.productVariationIcon,
                                  ),
                                  width: 26,
                                  color: dark ? Colors.white : TColors.primary,
                                  height: 26,
                                ),
                                Text(
                                  'Phân loại',
                                  style:
                                      Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: TSizes.spaceBetwwenItems / 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (brandImage.isNotEmpty) ...[
                          Image.network(
                            brandImage,
                            width: 20,
                            height: 20,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                          const SizedBox(width: TSizes.sm),
                        ],
                        Expanded(
                          child: Text(
                            product.brand?.title ?? '',
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: TSizes.sm, right: TSizes.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hasDiscount)
                                TProductPriceText(
                                  price: originalPrice.toString(),
                                  lineThrough: true,
                                  isLarge: false,
                                ),
                              TProductPriceText(
                                price: salePrice.toString(),
                                isLarge: true,
                                color: hasDiscount ? Colors.amber : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: TSizes.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (!hasVariants && inStock) ...[
                        GestureDetector(
                          onTap: () => _addToCart(product),
                          child: const Padding(
                            padding: EdgeInsets.only(right: 5),
                            child: SizedBox(
                              width: TSizes.iconLg,
                              height: TSizes.iconLg,
                              child: Center(
                                child: Image(
                                  image: AssetImage(TImages.shopping_cart_icon),
                                  width: 28,
                                  height: 28,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => _addToCart(product),
                            child: Container(
                              decoration: BoxDecoration(
                                color: TColors.primary,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                              child: const Text(
                                'Thêm vào giỏ',
                                style: TextStyle(color: Colors.white),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ] else if (!hasVariants && !inStock)
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: const BorderRadius.only(
                                bottomRight: Radius.circular(10),
                                bottomLeft: Radius.circular(10),
                              ),
                            ),
                            padding: const EdgeInsets.all(8),
                            child: Text(
                              'Hết hàng',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: GestureDetector(
                            onTap: () => _openProduct(product),
                            child: Container(
                              decoration: BoxDecoration(
                                color: TColors.primary,
                                borderRadius: const BorderRadius.only(
                                  bottomRight: Radius.circular(10),
                                  bottomLeft: Radius.circular(10),
                                ),
                              ),
                              padding: const EdgeInsets.all(8),
                              child: const Text(
                                'Xem chi tiết',
                                style: TextStyle(color: Colors.white),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
