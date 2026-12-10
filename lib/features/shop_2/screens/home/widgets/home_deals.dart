import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:online_shop/common/widgets/app/app_section_heading.dart';
import 'package:online_shop/common/widgets/app/app_shop_card.dart';
import 'package:online_shop/features/shop/products/product_detail.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:online_shop/utils/theme/tokens/app_corners.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_text_styles.dart';

/// Một sản phẩm đang giảm giá, kèm mức giảm tốt nhất còn mua được.
class _Deal {
  const _Deal(this.product, this.percent);
  final ProductModel product;
  final int percent;
}

/// Banner và dải ưu đãi dùng cùng danh sách để mức giảm tối đa khớp với các thẻ.
/// Xếp hạng theo mức giảm cao nhất của biến thể còn hàng để không sót món chỉ giảm ở biến thể.
/// Dùng cặp màu `primaryContainer` và `onPrimaryContainer` để chữ dễ đọc khi đổi màu chủ đạo.
class HomeDeals extends StatefulWidget {
  const HomeDeals({super.key, required this.onOpenStore});

  /// Để màn cha chọn đổi tab Cửa hàng hay mở màn riêng vì widget có thể nằm ngoài NavigationMenu.
  final VoidCallback onOpenStore;

  @override
  State<HomeDeals> createState() => _HomeDealsState();
}

class _HomeDealsState extends State<HomeDeals> {
  late final Future<List<_Deal>> _deals = _load();

  Future<List<_Deal>> _load() async {
    final rows = await Supabase.instance.client
        .from('products')
        .select('*,product_variations(*),brands(*)')
        .eq('is_active', true);
    final deals = <_Deal>[];
    for (final row in rows) {
      final product = ProductModel.fromJson(row);
      // Dùng chung cách tính giá của AppShopCard.
      final price = ShopPrice.of(product);
      if (!price.hasDiscount || !_inStock(product)) continue;
      deals.add(_Deal(product, price.percent));
    }
    // Nếu cùng mức giảm thì xếp theo ID để thứ tự ổn định.
    deals.sort((a, b) {
      final byPercent = b.percent.compareTo(a.percent);
      if (byPercent != 0) return byPercent;
      return (a.product.id ?? '').compareTo(b.product.id ?? '');
    });
    return deals;
  }

  static bool _inStock(ProductModel p) {
    final variations = p.variation ?? const [];
    return variations.isNotEmpty ? variations.any((v) => v.stock > 0) : (p.stock ?? 0) > 0;
  }

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    return FutureBuilder<List<_Deal>>(
      future: _deals,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const _HeroFrame(child: Center(child: CircularProgressIndicator()));
        }
        // Vẫn cho mở Cửa hàng khi tải ưu đãi lỗi.
        final deals = snap.data ?? const <_Deal>[];
        if (snap.hasError) {
          debugPrint('HomeDeals: tải ưu đãi lỗi: ${snap.error}');
        }
        if (deals.isEmpty) return _ExploreHero(onOpenStore: widget.onOpenStore);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DealHero(deal: deals.first),
            SizedBox(height: insets.lg),
            AppSectionHeading.shop(
              title: 'Đang giảm giá',
              actionLabel: 'Xem tất cả',
              onAction: widget.onOpenStore,
            ),
            SizedBox(height: insets.sm),
            SizedBox(
              height: AppShopStrip.height(context),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: deals.length,
                separatorBuilder: (_, __) => SizedBox(width: insets.md),
                itemBuilder: (_, i) => SizedBox(
                  width: AppShopStrip.cardWidth,
                  child: AppShopCard(product: deals[i].product),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}


class _HeroFrame extends StatelessWidget {
  const _HeroFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 176),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(AppCorners.xl),
        ),
        child: child,
      ),
    );
  }
}

class _DealHero extends StatelessWidget {
  const _DealHero({required this.deal});
  final _Deal deal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    final on = colors.onPrimaryContainer;
    final p = deal.product;
    final thumb = (p.thumbnail ?? '').trim();

    void open() => Get.to(() => ProductDetailScreen(productModel: p));

    return Semantics(
      container: true,
      label: 'Ưu đãi: ${p.title ?? ''}, giảm ${deal.percent} phần trăm',
      child: _HeroFrame(
        child: Padding(
          padding: EdgeInsets.all(insets.lg),
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'ƯU ĐÃI HÔM NAY',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: on,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: insets.xs),
                    Text(
                      'Giảm đến ${deal.percent}%',
                      style: AppTextStyles.display.copyWith(fontSize: 30, color: on, height: 1.1),
                    ),
                    SizedBox(height: insets.xs),
                    Text(
                      p.title ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(color: on),
                    ),
                    SizedBox(height: insets.md),
                    FilledButton.icon(
                      onPressed: open,
                      icon: const Icon(Icons.local_offer_outlined, size: 18),
                      label: const Text('Xem ưu đãi'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, AppInsets.minTouchTarget),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: insets.md),
              Expanded(
                flex: 5,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: GestureDetector(
                    onTap: open,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(AppCorners.lg),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(insets.sm),
                        child: thumb.isEmpty
                            ? Icon(Icons.shopping_bag_outlined, color: colors.primary, size: 48)
                            : CachedNetworkImage(
                                imageUrl: thumb,
                                fit: BoxFit.contain,
                                errorWidget: (_, __, ___) =>
                                    Icon(Icons.shopping_bag_outlined, color: colors.primary, size: 48),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExploreHero extends StatelessWidget {
  const _ExploreHero({required this.onOpenStore});
  final VoidCallback onOpenStore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimaryContainer;
    final insets = AppInsets.of(context);
    return _HeroFrame(
      child: Padding(
        padding: EdgeInsets.all(insets.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Khám phá cửa hàng',
              style: AppTextStyles.display.copyWith(fontSize: 28, color: on),
            ),
            SizedBox(height: insets.xs),
            Text(
              'Nước hoa Mykonos cho nam, nữ và unisex. Thanh toán qua VNPay.',
              style: theme.textTheme.bodyLarge?.copyWith(color: on),
            ),
            SizedBox(height: insets.md),
            FilledButton(
              onPressed: onOpenStore,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, AppInsets.minTouchTarget),
              ),
              child: const Text('Xem sản phẩm'),
            ),
          ],
        ),
      ),
    );
  }
}
