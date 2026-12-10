import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../features/shop/products/product_detail.dart';
import '../../../features/shop/screens/cart/controller/cart_controller.dart';
import '../../../features/shop/screens/cart/controller/cart_item_model.dart';
import '../../../utils/repository/product_model/product_model.dart';
import '../../../utils/repository/product_model/variation_model.dart';
import '../../../utils/theme/custom_themes/shadows.dart';
import '../../../utils/theme/tokens/app_corners.dart';
import '../../../utils/theme/tokens/app_insets.dart';
import '../../../utils/theme/tokens/app_palette.dart';
import '../../../utils/theme/tokens/app_text_styles.dart';
import 'app_price_text.dart';
import 'app_shimmer_box.dart';

/// Thẻ dùng chung cho Trang chủ và Cửa hàng.
/// Giữ trọn ảnh sản phẩm và chỉ hiện sao khi đã có đánh giá.
/// Sản phẩm có biến thể thì mở trang chi tiết để khách chọn loại.
class AppShopCard extends StatelessWidget {
  const AppShopCard({super.key, required this.product});

  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    final deal = ShopPrice.of(product);
    final variation = deal.variation;
    final original = deal.original;
    final price = deal.price;
    final hasDiscount = deal.hasDiscount;
    final percent = deal.percent;
    final variations = product.variation ?? const [];
    final hasVariations = variations.isNotEmpty;
    // Chỉ báo hết hàng khi tất cả biến thể đều hết.
    final soldOut = hasVariations
        ? variations.every((v) => v.stock < 1)
        : (product.stock ?? 0) < 1;
    final title = product.title ?? '';
    final brand = product.brand?.title ?? '';
    final rating = product.rating ?? 0;
    final showRating = product.ratingCount > 0 && rating > 0;
    const radius = BorderRadius.all(Radius.circular(AppCorners.lg));

    void openDetail() => Get.to(() => ProductDetailScreen(productModel: product));

    Future<void> addToCart() async {
      final id = product.id;
      if (id == null || id.isEmpty) return;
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
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('Đã thêm "$title" vào giỏ'),
          behavior: SnackBarBehavior.floating,
        ));
    }

    final unavailable = Center(
      child: Icon(Icons.image_not_supported_outlined, color: colors.onSurfaceVariant),
    );
    final thumb = (product.thumbnail ?? '').trim();

    final image = AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: colors.surfaceContainerHighest.withAlpha(110),
            child: Padding(
              padding: EdgeInsets.all(insets.sm),
              child: thumb.isEmpty
                  ? unavailable
                  : CachedNetworkImage(
                      imageUrl: thumb,
                      fit: BoxFit.contain,
                      placeholder: (_, __) => const AppShimmerBox(borderRadius: BorderRadius.zero),
                      errorWidget: (_, __, ___) => unavailable,
                    ),
            ),
          ),
          if (hasDiscount)
            PositionedDirectional(
              top: insets.sm,
              start: insets.sm,
              child: _Pill(
                text: '-$percent%',
                background: AppPalette.discount(colors.brightness),
                foreground: colors.brightness == Brightness.dark ? Colors.black : Colors.white,
              ),
            ),
          if (soldOut)
            Positioned.fill(
              child: ColoredBox(
                color: colors.surface.withAlpha(170),
                child: Center(
                  child: _Pill(
                    text: 'Hết hàng',
                    background: colors.inverseSurface,
                    foreground: colors.onInverseSurface,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final buyButton = SizedBox.square(
      dimension: AppInsets.minTouchTarget,
      child: hasVariations
          ? IconButton.filledTonal(
              tooltip: 'Chọn phân loại',
              onPressed: openDetail,
              icon: const Icon(Icons.tune_rounded),
            )
          : IconButton.filled(
              tooltip: soldOut ? 'Đã hết hàng' : 'Thêm vào giỏ',
              onPressed: soldOut ? null : addToCart,
              icon: const Icon(Icons.add_shopping_cart_rounded),
            ),
    );

    final details = Padding(
      padding: EdgeInsets.fromLTRB(insets.md, insets.sm, insets.sm, insets.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (brand.isNotEmpty)
            Text(
              brand.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.8),
            ),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(height: 1.3),
          ),
          if (showRating)
            Padding(
              padding: EdgeInsets.only(top: insets.xs),
              child: Row(
                children: [
                  const Icon(Icons.star_rounded, size: 16, color: Color(0xFFF5A623)),
                  SizedBox(width: insets.xs),
                  Flexible(
                    child: Text(
                      '${rating.toStringAsFixed(1)} (${product.ratingCount})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
            ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Co chữ giá gốc để giữ giá trên một dòng khi ô hẹp hoặc cỡ chữ lớn.
                    if (hasDiscount)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: AppPriceText(original, role: AppPriceRole.previous),
                      ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: AppPriceText(
                        price,
                        role: hasDiscount ? AppPriceRole.discount : AppPriceRole.regular,
                      ),
                    ),
                  ],
                ),
              ),
              buyButton,
            ],
          ),
        ],
      ),
    );

    return Semantics(
      label: [
        title,
        AppPriceText.formatVnd(price),
        if (hasDiscount) 'giảm $percent phần trăm',
        if (soldOut) 'hết hàng',
      ].join(', '),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [TShadowStyle.product(colors.brightness)],
        ),
        child: Material(
          color: colors.surfaceContainerLowest,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: openDetail,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [image, Expanded(child: details)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Thẻ sản phẩm và dải ưu đãi dùng chung cách tính giá và mức giảm.
/// Ưu tiên biến thể mặc định nếu còn hàng, rồi tới biến thể còn hàng đầu tiên.
/// Nếu hết tất cả, dùng biến thể mặc định. Nếu biến thể có giá thấp hơn giá gốc
/// của sản phẩm cha đang giảm, lấy giá cha để so. Bỏ qua giá bán từ 0 trở xuống.
/// Tính phần trăm bằng số nguyên và làm tròn đến hàng đơn vị.
class ShopPrice {
  const ShopPrice._(this.variation, this.original, this.price);

  factory ShopPrice.of(ProductModel product) {
    final variations = product.variation ?? const <ProductVariantionsModel>[];
    ProductVariantionsModel? chosen;
    if (variations.isNotEmpty) {
      chosen = variations.firstWhereOrNull((v) => v.isDefault == true && v.stock > 0) ??
          variations.firstWhereOrNull((v) => v.stock > 0) ??
          product.preferredVariation;
    }
    var original = chosen?.price ?? product.price ?? 0;
    var price = chosen?.effectivePrice ?? product.effectivePrice;
    final parentPrice = product.price ?? 0;
    final parentOnSale = product.salesPrice != null && product.salesPrice! > 0;
    if (chosen != null && parentOnSale && parentPrice > original) original = parentPrice;
    if (price <= 0) price = original;
    return ShopPrice._(chosen, original, price);
  }

  final ProductVariantionsModel? variation;
  final int original;
  final int price;

  bool get hasDiscount => original > 0 && price > 0 && price < original;

  int get percent => hasDiscount ? ((original - price) * 100 + original ~/ 2) ~/ original : 0;
}

/// Chiều cao dải ngang và lưới tính theo cỡ chữ của thiết bị để giá và nút không bị tràn.
abstract final class AppShopStrip {
  static const double cardWidth = 172;

  /// Dùng [TextPainter] đo vùng chữ dưới ảnh. Luôn chừa chỗ cho dòng sao để các thẻ cao bằng nhau.
  static double detailsHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final textTheme = Theme.of(context).textTheme;
    final insets = AppInsets.of(context);

    double lines(TextStyle? style, int count) {
      final painter = TextPainter(
        text: TextSpan(text: List.filled(count, 'Ág').join('\n'), style: style),
        textScaler: scaler,
        textDirection: TextDirection.ltr,
        maxLines: count,
      )..layout();
      final h = painter.height;
      painter.dispose();
      return h;
    }

    final brand = lines(textTheme.labelSmall?.copyWith(letterSpacing: 0.8), 1);
    final title = lines(textTheme.titleMedium?.copyWith(height: 1.3), 2);
    final ratingText = lines(textTheme.labelMedium, 1);
    final rating = insets.xs + (ratingText > 16 ? ratingText : 16);
    final priceBlock = lines(AppTextStyles.body, 1) + lines(AppTextStyles.price, 1);
    final buyRow = priceBlock > AppInsets.minTouchTarget ? priceBlock : AppInsets.minTouchTarget;
    // Tính cả khoảng đệm trên dưới và khoảng trống tối thiểu cho Spacer.
    return (insets.sm * 2 + brand + title + rating + insets.sm + buyRow).ceilToDouble();
  }

  /// Chiều cao trọn thẻ khi bề rộng là [width].
  static double heightFor(BuildContext context, double width) =>
      width + detailsHeight(context);

  /// Chiều cao dải ngang (thẻ rộng [cardWidth]) cộng chỗ cho bóng đổ.
  static double height(BuildContext context) => heightFor(context, cardWidth) + 8;
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.background, required this.foreground});

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppCorners.xl),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: insets.sm, vertical: insets.xs / 2),
        child: Text(
          text,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w800,
              ),
        ),
      ),
    );
  }
}
