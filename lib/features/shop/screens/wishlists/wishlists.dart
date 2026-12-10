import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/t_rounded_image.dart';
import 'package:online_shop/features/shop/products/product_detail.dart';
import 'package:online_shop/features/shop/screens/cart/cart.dart';
import 'package:online_shop/features/shop/screens/home/widgets/cart_menu.dart';
import 'package:online_shop/features/shop/screens/wishlists/controller/whishlist_controller.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/constants/text_strings.dart';
import 'package:online_shop/utils/helpers/helper_function.dart';

class FavouriteScreen extends StatefulWidget {
  const FavouriteScreen({super.key});

  @override
  State<FavouriteScreen> createState() => _FavouriteScreenState();
}

class _FavouriteScreenState extends State<FavouriteScreen> {
  final controller = Get.find<WishlistController>();

  @override
  void initState() {
    super.initState();
    controller.loadWishlist();
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunction.isDarkMode(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(TText.third_screen_text),
        actions: [
          TCartCounterIcon(
            onPressed:
                () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const CartScreen()),
                ),
            iconColor: TColors.primary,
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.5, 0.5),
            radius: 1.8,
            colors: [
              TColors.primary.withOpacity(0.18),
              TColors.accent.withOpacity(0.12),
              dark
                  ? Colors.black.withOpacity(0.05)
                  : Colors.white.withOpacity(0.05),
            ],
          ),
        ),
        child: Obx(() {
          if (controller.wishlist.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(TSizes.defaultSpace),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.favorite_border,
                      size: 56,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Chưa có sản phẩm yêu thích',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Bấm biểu tượng trái tim ở trang sản phẩm để lưu lại.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: TSizes.sm),
            itemCount: controller.wishlist.length,
            itemBuilder: (context, index) {
              final product = controller.wishlist[index];
              return GestureDetector(
                onTap:
                    () => Get.to(
                      () => ProductDetailScreen(productModel: product),
                    ),
                child: ListTile(
                  title: Row(
                    children: [
                      TRoundedImage(
                        imageUrl: product.thumbnail ?? '',
                        width: 50,
                        height: 50,
                        isNetworkImage: true,
                        backgroundColor: Colors.transparent,
                      ),
                      const SizedBox(width: TSizes.spaceBetwwenItems),
                      Flexible(
                        child: Text(
                          product.title ?? 'Sản phẩm chưa có tên',
                          style: Theme.of(context).textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis,
                          softWrap: true,
                        ),
                      ),
                    ],
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed:
                        () => controller.removeFromWishlist(
                          product.id ?? '',
                        ),
                  ),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}
