import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_empty_state.dart';
import 'package:online_shop/common/widgets/app/app_section_heading.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';

import 'controller/search_controller.dart';
import 'widgets/filer_drawer.dart';
import 'widgets/product_item_search.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialBrand, this.initialCategory});

  final String? initialBrand;
  final String? initialCategory;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final controller = Get.put(ProductSearchController());

  @override
  void initState() {
    super.initState();
    controller.fetchCategories();
    if (widget.initialBrand != null || widget.initialCategory != null) {
      controller.updateFilters(
        brand: widget.initialBrand ?? '',
        category: widget.initialCategory ?? '',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tìm kiếm'),
        actions: [
          Builder(
            builder: (context) => IconButton(
              tooltip: 'Bộ lọc',
              icon: const Icon(Icons.tune),
              onPressed: () => Scaffold.of(context).openEndDrawer(),
            ),
          ),
        ],
      ),
      endDrawer: FilterDrawer(controller: controller),
      body: Padding(
        padding: EdgeInsets.fromLTRB(insets.lg, insets.sm, insets.lg, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: insets.md,
          children: [
            const AppSectionHeading(title: 'Tìm sản phẩm'),
            TextField(
              onChanged: controller.updateSearch,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                labelText: 'Tên sản phẩm',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            Expanded(
              child: Obx(() {
                final products = controller.searchResults;
                final count = products.length;
                final hasCriteria = controller.searchText.value.isNotEmpty ||
                    controller.selectedBrand.value.isNotEmpty ||
                    controller.selectedCategory.value.isNotEmpty;
                if (controller.isLoading.value) {
                  return const Center(child: CircularProgressIndicator());
                }
                // Hiện lỗi tải riêng với trường hợp không có kết quả.
                if (controller.loiTimKiem.value case final loi?) {
                  return AppEmptyState(
                    title: loi,
                    icon: Icons.wifi_off,
                    actionLabel: 'Thử lại',
                    onAction: controller.fetchSearchResults,
                  );
                }
                if (count == 0) {
                  return AppEmptyState(
                    title: hasCriteria ? 'Không tìm thấy sản phẩm' : 'Tìm trong cửa hàng',
                    message: hasCriteria ? 'Thử từ khóa hoặc bộ lọc khác.' : null,
                    icon: Icons.search,
                  );
                }
                return ListView.separated(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.only(bottom: insets.lg),
                  itemCount: count + 1,
                  separatorBuilder: (_, __) => SizedBox(height: insets.sm),
                  itemBuilder: (context, index) => index == 0
                      ? const AppSectionHeading(title: 'Kết quả tìm kiếm')
                      : TProductItemSearch(productModel: products[index - 1]),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
