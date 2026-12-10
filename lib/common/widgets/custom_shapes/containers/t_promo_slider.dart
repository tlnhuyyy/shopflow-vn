import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/circular_container.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/rounded_container.dart';
import 'package:online_shop/features/shop/controllers/home_controller.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/t_rounded_image.dart';
import 'package:online_shop/features/shop/products/product_detail.dart';
import 'package:online_shop/navigation_menu.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:get/get.dart';
import 'package:online_shop/utils/helpers/helper_function.dart';
import 'package:online_shop/utils/helpers/models/banner_model.dart';

class TPromoSlider extends StatefulWidget {
  const TPromoSlider({super.key, this.isPadding = true, this.position = 'home'});
  final bool? isPadding;
  final String position;

  @override
  State<TPromoSlider> createState() => _TPromoSliderState();
}

class _TPromoSliderState extends State<TPromoSlider> {
  final controller = Get.put(HomeController());
  late Future<List<BannerModel>> _banners = controller.fetchBanners(widget.position);
  int _index = 0;

  @override
  void didUpdateWidget(covariant TPromoSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.position != oldWidget.position) {
      _banners = controller.fetchBanners(widget.position);
      _index = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunction.isDarkMode(context);
    final navController = Get.put(NaviagtionController());
    return FutureBuilder<List<BannerModel>>(
      future: _banners,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
        // Hiện báo lỗi tải riêng với trường hợp chưa có banner.
        if (snapshot.hasError) {
          debugPrint('TPromoSlider: tải banner thất bại (position=${widget.position}): ${snapshot.error}');
          return const SizedBox.shrink();
        }
        final filteredBanners = snapshot.data ?? [];
        if (filteredBanners.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            children: [
              TRoundedContainer(
                showBorder: true,
                padding: widget.isPadding == true ? EdgeInsets.all(TSizes.sm) : null,
                backgroundColor:
                    dark
                        ? Colors.white.withOpacity(0.05)
                        : Colors.white.withOpacity(0.05),
                borderColor:
                    dark
                        ? Colors.grey.withOpacity(0.5)
                        : TColors.grey.withOpacity(0.5),
                child: CarouselSlider(
                  options: CarouselOptions(
                    autoPlay: filteredBanners.length > 1,
                    autoPlayInterval: const Duration(seconds: 3),
                    viewportFraction: 1,
                    onPageChanged:
                        (index, _) => setState(() => _index = index),
                  ),
                  items:
                      filteredBanners.map((banner) {
                        final redirectTarget = banner.redirectScreen?.trim();
                        return GestureDetector(
                          onTap: redirectTarget == null || redirectTarget.isEmpty ? null : () async {
                            final target = redirectTarget;
                            if (target == 'store') {
                              navController.selectedIndex.value = 1;
                              Get.until((route) => route.isFirst);
                              return;
                            }
                            // Báo cho khách khi không mở được banner và ghi log đích sai cấu hình.
                            final id = target.startsWith('product:')
                                ? target.substring('product:'.length)
                                : null;
                            if (id == null || int.tryParse(id) == null) {
                              debugPrint('TPromoSlider: banner có đích không hợp lệ: "$target"');
                              Get.snackbar('Sản phẩm', 'Banner này đang cấu hình sai, chưa mở được.');
                              return;
                            }
                            try {
                              final product = await controller.fetchProductById(id);
                              if (!mounted) return;
                              if (product != null) {
                                Get.to(() => ProductDetailScreen(productModel: product));
                                return;
                              }
                            } catch (e, st) {
                              debugPrint('TPromoSlider: fetchProductById($id) lỗi: $e\n$st');
                              if (!mounted) return;
                            }
                            Get.snackbar('Sản phẩm', 'Không thể mở sản phẩm này.');
                          },

                          child: TRoundedImage(
                            imageUrl: banner.imageUrl ?? '',
                            borderRadius: 15,
                            width: widget.isPadding == true ? null : double.infinity,
                            fit: BoxFit.cover,
                            isNetworkImage: true,
                            backgroundColor: Colors.transparent,
                            applyImageRadius: false,
                          ),
                        );
                      }).toList(),
                ),
              ),
              const SizedBox(height: TSizes.spaceBetwwenItems),
              if (filteredBanners.length > 1) Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(
                    filteredBanners.length,
                    (i) => TCircularContainer(
                      width: 20,
                      height: 4,
                      margin: const EdgeInsets.only(right: 10),
                      backgroundColor:
                          _index == i
                              ? TColors.primary
                              : Colors.grey,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
