import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:online_shop/common/styles/layouts/grid_view_layout.dart';
import 'package:online_shop/common/widgets/custom_shapes/appbar/appbar.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/section_heading.dart';
import 'package:online_shop/common/widgets/icons/circular_icons.dart';
import 'package:online_shop/features/shop/products/controller/product_controller.dart';
import 'package:online_shop/features/shop/products/widgets/bottom_add_card.dart';
import 'package:online_shop/features/shop/products/widgets/product_attributes.dart';

import 'package:online_shop/features/shop/products/widgets/t_product_meta_data.dart';
import 'package:online_shop/features/shop/products/widgets/scent_profile.dart';
import 'package:online_shop/features/shop/products/widgets/t_product_slider.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_controller.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/features/shop/screens/cart/cart.dart';
import 'package:online_shop/features/shop/screens/home/controllers/home_controllers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/features/shop/screens/store/widgets/product_grid_item.dart';
import 'package:online_shop/features/shop/screens/wishlists/controller/whishlist_controller.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:online_shop/utils/repository/product_model/variation_model.dart';
import 'package:readmore/readmore.dart';
import 'package:get/get.dart';

class ProductDetailScreen extends StatefulWidget {
  ProductDetailScreen({
    super.key,
    this.productModel,
    this.requireVariationSelection = false,
  });

  final ProductModel? productModel;
  final bool requireVariationSelection;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
  bool _isAvailable = false;
  bool _isReviewEnabled = true;

  String _reviewsLength = '';
  Map<String, String> parseAttributes(dynamic jsonAttrs) {
    if (jsonAttrs == null) return {};
    // Chuẩn hóa khóa và giá trị từ JSON thành chuỗi.
    return Map<String, String>.from(jsonAttrs);
  }

  late Map<String, String> savedAttrs;
}

/// Tháp hương nằm cuối mô tả để tìm kiếm được. Ẩn phần đó nếu đã hiện mục Thông tin mùi hương.
String _moTaKhongTrungNotHuong(ProductModel product) {
  final moTa = product.description ?? '';
  if (product.scent == null) return moTa;
  final cat = RegExp(r'\n\n(Hương đầu:|Nốt hương chính:)').firstMatch(moTa);
  return cat == null ? moTa : moTa.substring(0, cat.start).trim();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  ProductVariantionsModel? selectedVariation;
  bool _addingForCheckout = false;
  late final bool _batBuocChon;
  final homeController = Get.put(HomeControllers());
  // Giữ Future để chọn dung tích hoặc bật yêu thích không làm tải lại ảnh.
  late final Future<List<String>> _anhSanPham;
  // Tải gợi ý riêng để giữ nguyên danh sách và vị trí cuộn của Trang chủ và Cửa hàng.
  late final Future<List<ProductModel>> _sanPhamTuongTu;
  @override
  void initState() {
    super.initState();
    final product = widget.productModel!;
    _anhSanPham = ProductController.instance.fetchPromoImagesFromSupabase(
      product.id!,
    );
    _sanPhamTuongTu = _taiSanPhamTuongTu(product.id!);
    // Yêu cầu khách tự chọn nếu sản phẩm có từ hai dung tích để tránh mua nhầm.
    _batBuocChon =
        widget.requireVariationSelection ||
        (product.variation?.length ?? 0) > 1;
    if (!_batBuocChon) {
      selectedVariation = product.preferredVariation;
    }
    widget._isAvailable = (selectedVariation?.stock ?? product.stock ?? 0) > 0;
    homeController.getAppReviewEnabled().then((enabled) {
      if (mounted) setState(() => widget._isReviewEnabled = enabled);
    });
  }

  /// Gợi ý tối đa sáu sản phẩm đang bán cùng danh mục và bỏ sản phẩm đang xem.
  /// ProductModel chưa giữ mã danh mục nên cần đọc riêng.
  Future<List<ProductModel>> _taiSanPhamTuongTu(String productId) async {
    final client = Supabase.instance.client;
    final hienTai =
        await client
            .from('products')
            .select('category_id')
            .eq('id', productId)
            .maybeSingle();
    final danhMuc = hienTai?['category_id'];

    var query = client
        .from('products')
        .select('*,product_variations(*),brands(*)')
        .eq('is_active', true)
        .neq('id', productId);
    if (danhMuc != null) query = query.eq('category_id', danhMuc);

    final rows = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(6);
    return rows.map((json) => ProductModel.fromJson(json)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final controllerWhishlist = Get.find<WishlistController>();

    final productModel = widget.productModel!;
    final originalPrice = selectedVariation?.price ?? productModel.price ?? 0;
    final salePrice =
        selectedVariation?.effectivePrice ?? productModel.effectivePrice;
    final hasDiscount = salePrice < originalPrice;
    final hasVariations = productModel.variation?.isNotEmpty == true;
    return Scaffold(
      bottomNavigationBar:
          hasVariations
              ? (selectedVariation != null
                  ? TBottomAddCart(
                    isVariation: true,
                    productModel: productModel,
                    productID: selectedVariation!.id,
                    stock: selectedVariation!.stock,
                    productName: widget.productModel!.title!,
                    variationAttributes: selectedVariation!.attributesValues,
                    productImage:
                        selectedVariation!.image.value.isEmpty
                            ? productModel.thumbnail ?? ''
                            : selectedVariation!.image.value,
                    isAvailable:
                        selectedVariation!.stock > 0,
                    productPrice: selectedVariation!.effectivePrice.toString(),
                  )
                  : const SizedBox.shrink())
              : TBottomAddCart(
                productModel: productModel,
                isVariation: false,
                stock: widget.productModel!.stock,
                productID: widget.productModel!.id!,
                productName: widget.productModel!.title!,
                productImage: widget.productModel!.thumbnail ?? '',
                isAvailable:
                    (widget.productModel!.stock ?? 0) > 0,
                productPrice: salePrice.toString(),
              ),

      body: Container(
        color: Theme.of(context).colorScheme.surface,
        child: SingleChildScrollView(
          child: Column(
            children: [
              TAppBar(
                showBackArrrow: true,
                actions: [
                  Obx(() {
                    return TCircularIcon(
                      icon: Iconsax.heart,
                      color:
                          (!controllerWhishlist.isInWishlist(
                                widget.productModel!.id!,
                              )
                              ? Colors.grey
                              : Colors.red),
                      onPressed: () {
                        if (!controllerWhishlist.isInWishlist(
                          widget.productModel!.id!,
                        )) {
                          controllerWhishlist.addToWishlist(
                            widget.productModel!,
                          );
                          Get.snackbar(
                            'Đã thêm vào yêu thích',
                            'Đã thêm ${widget.productModel!.title!} vào danh sách yêu thích.',
                            backgroundColor: TColors.primary,
                            colorText: Colors.white,
                          );
                        } else {
                          controllerWhishlist.removeFromWishlist(
                            widget.productModel!.id!,
                          );
                          Get.snackbar(
                            'Đã bỏ yêu thích',
                            'Đã bỏ ${widget.productModel!.title!} khỏi danh sách yêu thích.',
                            backgroundColor: TColors.primary,
                            colorText: Colors.white,
                          );
                        }
                      },
                    );
                  }),
                ],
              ),
              const SizedBox(height: TSizes.spaceBetwwenItems),
              Column(
                children: [
                  FutureBuilder<List<String>>(
                    future: _anhSanPham,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const CircularProgressIndicator();
                      } else if (snapshot.hasError) {
                        return const Text('Không thể tải hình ảnh sản phẩm.');
                      } else if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return const Text('Chưa có hình ảnh');
                      }

                      return TProductSlider(images: snapshot.data!);
                    },
                  ),
                ],
              ),

              Padding(
                padding: EdgeInsets.only(
                  right: TSizes.defaultSpace,
                  left: TSizes.defaultSpace,
                  bottom: TSizes.defaultSpace,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TProductMetaData(
                      productModel: productModel,
                      rating: widget.productModel!.rating.toString()!,
                      productName: widget.productModel!.title!,
                      productPrice: originalPrice.toString(),
                      isNewArrival:
                          widget.productModel!.offerValue == 'newArrival',
                      isDiscount: hasDiscount,
                      brandName: widget.productModel!.brand?.title ?? '',
                      stock: widget.productModel!.stock,
                      isFreeDelivery:
                          widget.productModel!.offerValue == 'freeDelivery',
                      discountPrice: hasDiscount ? salePrice.toString() : '',

                      isVariation: hasVariations,
                      productDescription:
                          widget.productModel!.description ?? '',
                      brandImage: widget.productModel!.brand?.imageUrl ?? '',
                    ),

                    if (hasVariations)
                      Container(
                        decoration: BoxDecoration(
                          color:
                              Theme.of(context).colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(
                            TSizes.cardRadiusLg,
                          ),
                          border: Border.all(
                            color:
                                Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerLow,
                            width: 1,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(TSizes.sm),
                          child: ProductVariationSelector(
                            variations: productModel.variation ?? [],
                            selectDefault: !_batBuocChon,
                            productAttributes:
                                widget.productModel!.productAttributes ?? [],
                            onVariationSelected: (variation) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted) return;
                                setState(() {
                                  selectedVariation = variation;
                                  widget._isAvailable =
                                      (variation?.stock ?? 0) > 0;
                                });
                              });
                            },
                          ),
                        ),
                      ),
                    const SizedBox(height: TSizes.spaceBetwwenSections),

                    AppButton(
                      label: 'Mua ngay',
                      onPressed:
                          !_addingForCheckout &&
                                  (hasVariations
                                          ? selectedVariation?.stock ?? 0
                                          : productModel.stock ?? 0) >
                                      0
                              ? () async {
                                setState(() => _addingForCheckout = true);
                                final variant = selectedVariation;
                                final added = await Get.find<CartController>()
                                    .addToCart(
                                      CartItem(
                                        id: productModel.id!,
                                        title: productModel.title ?? '',
                                        image: productModel.thumbnail ?? '',
                                        quantity: 1,
                                        price: salePrice,
                                        variationID: variant?.id,
                                        variationAttributes:
                                            variant?.attributesValues ?? {},
                                      ),
                                    );
                                if (!mounted) return;
                                setState(() => _addingForCheckout = false);
                                // Mở giỏ để khách xem các món trước khi chuyển sang thanh toán.
                                if (added) Get.to(() => const CartScreen());
                              }
                              : null,
                      loading: _addingForCheckout,
                    ),

                    const SizedBox(height: TSizes.spaceBetwwenItems),
                    if (productModel.scent case final scent?) ...[
                      ScentProfile(scent: scent),
                      const SizedBox(height: TSizes.spaceBetwwenSections),
                    ],
                    // Ẩn mô tả khi phần nốt hương đã hiện cùng nội dung.
                    if (productModel.scent == null &&
                        _moTaKhongTrungNotHuong(
                          productModel,
                        ).trim().isNotEmpty) ...[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          Text(
                            'Mô tả',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: TSizes.spaceBetwwenItems),
                          ReadMoreText(
                            _moTaKhongTrungNotHuong(productModel),
                            textAlign: TextAlign.start,

                            trimLines: 2,
                            trimLength: 100,
                            trimMode: TrimMode.Length,
                            trimCollapsedText: ' Xem thêm',
                            trimExpandedText: ' Thu gọn',
                            moreStyle: TextStyle(
                              fontSize: TSizes.fontSizeSm,
                              fontWeight: FontWeight.w800,
                            ),
                            lessStyle: TextStyle(
                              fontSize: TSizes.fontSizeSm,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),

                      const Divider(),
                    ],
                  ],
                ),
              ),

              Padding(
                padding: const EdgeInsets.only(left: TSizes.lg),
                child: TSectionHeading(title: 'Sản phẩm tương tự'),
              ),

              FutureBuilder<List<ProductModel>>(
                future: _sanPhamTuongTu,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Lottie.asset(
                      TImages.loading_animation,
                      width: 100,
                      height: 100,
                    );
                  }
                  final items = snapshot.data ?? const <ProductModel>[];
                  if (snapshot.hasError || items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(TSizes.md),
                      child: Text(
                        snapshot.hasError
                            ? 'Không tải được sản phẩm tương tự.'
                            : 'Chưa có sản phẩm tương tự',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    );
                  }
                  return GridViewLayout(
                    itemCount: items.length,
                    itemBuilder:
                        (_, index) =>
                            TProductGridItem(productModel: items[index]),
                    shrinkWrap: true,
                  );
                },
              ),
              const SizedBox(height: TSizes.spaceBetwwenSections),
            ],
          ),
        ),
      ),
    );
  }
}
