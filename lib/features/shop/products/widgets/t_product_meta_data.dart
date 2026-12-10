import 'package:online_shop/utils/formatters/vnd.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/utils/theme/tokens/app_palette.dart';
import 'package:online_shop/utils/theme/tokens/app_text_styles.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/rounded_container.dart';
import 'package:online_shop/features/shop/products/widgets/product_reviews/product_reviews.dart';
import 'package:online_shop/features/shop/products/widgets/product_reviews/t_rating_and_share.dart';
import 'package:online_shop/features/shop/screens/home/controllers/home_controllers.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:online_shop/features/shop/products/controller/time_get_controller.dart';

class TProductMetaData extends StatefulWidget {
  const TProductMetaData({
    super.key,
    required this.productName,
    required this.productPrice,
    this.isNewArrival = false,
    this.isDiscount = false,
    this.brandName = '',
    this.stock,
    this.isFreeDelivery = false,
    this.discountPrice = '',
    this.isVariation = false,
    this.productDescription = '',
    this.brandImage = '',
    required this.productModel,
    required this.rating,
  });

  final String productName,
      productPrice,
      brandName,
      discountPrice,
      productDescription,
      brandImage,
      rating;
  final bool isNewArrival, isDiscount, isFreeDelivery, isVariation;
  final int? stock;
  final ProductModel productModel;

  @override
  State<TProductMetaData> createState() => _TProductMetaDataState();
}

class _TProductMetaDataState extends State<TProductMetaData> {
  final timeGetController = Get.put(TimeGetController());
  final homeController = Get.put(HomeControllers());

  int? dDay;
  int? dMonth;
  bool _deliveryLoaded = false;
  bool _isReview = true;
  bool _isApprovedReviewed = true;

  final storage = GetStorage();

  @override
  void initState() {
    super.initState();

    homeController.getAppReviewEnabled().then((enable) {
      if (mounted) setState(() => _isReview = enable);
    });

    homeController.getApprovedReviewed().then((enable) {
      if (mounted) setState(() => _isApprovedReviewed = enable);
    });

    timeGetController.getDeliveryTime().then((value) {
      if (!mounted) return;
      if (value != null && value > 0) {
        final deliveryDate = DateTime.now().add(Duration(days: value));
        setState(() {
          dDay = deliveryDate.day;
          dMonth = deliveryDate.month;
          _deliveryLoaded = true;
        });
      } else {
        setState(() => _deliveryLoaded = true);
      }
    });
  }

  String? _khoangGia() {
    final gia =
        (widget.productModel.variation ?? const [])
            .map((v) => v.effectivePrice)
            .where((p) => p > 0)
            .toList();
    if (gia.isEmpty) return null;
    gia.sort();
    final thap = AppPriceText.formatVnd(gia.first);
    if (gia.first == gia.last) return thap;
    return '$thap – ${AppPriceText.formatVnd(gia.last)}';
  }

  @override
  Widget build(BuildContext context) {
    final int original = readVnd(widget.productPrice) ?? 0;
    final int discount = readVnd(widget.discountPrice) ?? 0;
    // Giá bán bằng 0 nghĩa là chưa đặt giá giảm.
    final bool showDiscount =
        widget.isDiscount && discount > 0 && discount < original;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                widget.productName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            Row(
              children: [
                if (widget.isNewArrival)
                  Image.asset(TImages.new_arrival_icon, width: 50, height: 50),
                if (widget.isFreeDelivery)
                  Column(
                    children: [
                      Image.asset(
                        TImages.freeDeliveryIcon,
                        width: 30,
                        height: 30,
                      ),
                      Text(
                        'Miễn phí giao hàng',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),

        Wrap(
          spacing: TSizes.sm,
          runSpacing: TSizes.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Dùng tên hãng vì `logo_url` có thể trỏ đến ảnh của sản phẩm khác.
            if (widget.brandName.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified,
                      size: 16,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        widget.brandName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              ),
            if (_isReview)
              GestureDetector(
                onTap:
                    () => Get.to(
                      () => ProductReviewsScreen(
                        productID: widget.productModel.id!,
                        isApprovedReview: _isApprovedReviewed,
                      ),
                    ),
                child: TRatingAndShare(
                  productModel: widget.productModel,
                  rating: widget.rating,
                ),
              ),
          ],
        ),
        if (showDiscount) const SizedBox(height: TSizes.sm),

        if (!widget.isVariation)
          // Dùng AppPriceText để giá giống trên thẻ sản phẩm.
          Wrap(
            spacing: TSizes.sm,
            runSpacing: TSizes.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                AppPriceText.formatVnd(showDiscount ? discount : original),
                style: AppTextStyles.price.copyWith(
                  fontSize: 26,
                  color:
                      showDiscount
                          ? AppPalette.discount(Theme.of(context).brightness)
                          : AppPalette.price(Theme.of(context).brightness),
                ),
              ),
              if (showDiscount) ...[
                AppPriceText(original, role: AppPriceRole.previous),
                TRoundedContainer(
                  radius: TSizes.xs,
                  backgroundColor: Theme.of(context).colorScheme.errorContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: TSizes.xs + 2,
                    vertical: 2,
                  ),
                  child: Text(
                    // Làm tròn giống ShopPrice.percent để thẻ và trang chi tiết cùng mức giảm.
                    '-${((original - discount) * 100 + original ~/ 2) ~/ original}%',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),

        // Hiện khoảng giá trước khi khách chọn dung tích.
        if (widget.isVariation)
          if (_khoangGia() case final gia?)
            Text(
              gia,
              style: AppTextStyles.price.copyWith(
                fontSize: 22,
                color: AppPalette.price(Theme.of(context).brightness),
              ),
            ),

        const SizedBox(height: TSizes.spaceBetwwenItems / 1.5),

        if (!widget.isVariation)
          Row(
            children: [
              Text(
                (widget.stock != null && widget.stock! > 0)
                    ? '🟢 Còn hàng'
                    : '🔴 Hết hàng',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),

        const SizedBox(height: TSizes.sm),

        Text(
          (dDay != null && dMonth != null)
              ? 'Dự kiến giao: ngày $dDay tháng $dMonth'
              : (_deliveryLoaded
                  ? 'Dự kiến giao: 2–4 ngày làm việc'
                  : 'Đang tính thời gian giao hàng...'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),

        const SizedBox(height: TSizes.sm),

        const Text('Phí giao hàng được tính theo địa chỉ khi đặt hàng.'),

        const SizedBox(height: TSizes.spaceBetwwenItems / 1.5),
      ],
    );
  }
}
