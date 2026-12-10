import 'package:flutter/material.dart';
import 'package:online_shop/features/shop/screens/cart/cart.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_empty_state.dart';
import 'package:online_shop/common/widgets/app/app_section_heading.dart';
import 'package:online_shop/common/widgets/app/app_shop_card.dart';
import 'package:online_shop/common/widgets/app/app_transitions.dart';
import 'package:online_shop/features/shop/screens/home/widgets/cart_menu.dart';
import 'package:online_shop/features/shop/screens/store/controller/store_controller.dart';
import 'package:online_shop/features/shop_2/screens/home/widgets/t_tab_bar_view_cat.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_times.dart';

import 'widgets/catalog_product_tile.dart';

class StoreScreen extends StatelessWidget {
  StoreScreen({super.key});

  final StoreController storeController = Get.put(StoreController());

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Cửa hàng'),
      actions: [
        TCartCounterIcon(
          onPressed:
              () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => const CartScreen()),
              ),
          iconColor: Theme.of(context).colorScheme.primary,
        ),
      ],
    ),
    body: const StoreCatalog(),
  );
}

class StoreCatalog extends StatelessWidget {
  const StoreCatalog({super.key, this.showCategories = true});

  final bool showCategories;

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    if (!showCategories) return const _FeaturedProducts();
    return ListView(
      padding: EdgeInsets.all(insets.lg),
      children: [
        AppTransitions.rise(
          context,
          delay: AppTimes.fast,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: insets.sm,
            children: const [
              AppSectionHeading.shop(title: 'Danh mục'),
              TTabViewICategory(isTab1: false),
            ],
          ),
        ),
        SizedBox(height: insets.lg),
        const _FeaturedProducts(),
      ],
    );
  }
}

class _FeaturedProducts extends StatelessWidget {
  const _FeaturedProducts();

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<StoreController>();
    final insets = AppInsets.of(context);

    return AppTransitions.rise(
      context,
      delay: AppTimes.med,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: insets.md,
        children: [
          const AppSectionHeading.shop(title: 'Dành cho bạn'),
          Obx(() {
            final loading = controller.isLoading.value;
            final products = controller.products;
            final count = products.length;
            final hasMore = controller.hasMore.value;
            if (loading && count == 0) {
              return const Center(child: CircularProgressIndicator());
            }
            if (count == 0 && controller.loadError.value) {
              return AppEmptyState(
                title: 'Không tải được sản phẩm',
                message: 'Kiểm tra kết nối mạng rồi thử lại.',
                icon: Icons.wifi_off_outlined,
                actionLabel: 'Thử lại',
                onAction: () => controller.fetchProducts(),
              );
            }
            if (count == 0) {
              return const AppEmptyState(title: 'Chưa có sản phẩm');
            }
            return Column(
              spacing: insets.md,
              children: [
                LayoutBuilder(
                  builder: (context, box) {
                    // Tính chiều cao theo ảnh vuông và cỡ chữ để giá và nút không bị tràn.
                    final columns = (box.maxWidth / 200).floor().clamp(2, 4);
                    final cellWidth =
                        (box.maxWidth - insets.md * (columns - 1)) / columns;
                    return GridView.builder(
                      shrinkWrap: true,
                      primary: false,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: AppShopStrip.heightFor(
                          context,
                          cellWidth,
                        ),
                        mainAxisSpacing: insets.md,
                        crossAxisSpacing: insets.md,
                      ),
                      itemCount: count,
                      itemBuilder:
                          (context, index) =>
                              CatalogProductTile(product: products[index]),
                    );
                  },
                ),
                if (loading)
                  const CircularProgressIndicator()
                else if (controller.loadError.value) ...[
                  Text(
                    'Không tải thêm được sản phẩm. Kiểm tra mạng rồi thử lại.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  AppButton(
                    label: 'Thử lại',
                    variant: AppButtonVariant.secondary,
                    onPressed: () => controller.fetchProducts(loadMore: true),
                  ),
                ] else if (hasMore)
                  AppButton(
                    label: 'Xem thêm sản phẩm',
                    variant: AppButtonVariant.secondary,
                    onPressed: () => controller.fetchProducts(loadMore: true),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}
