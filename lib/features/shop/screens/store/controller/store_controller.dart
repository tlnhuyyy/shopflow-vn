import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';

class StoreController extends GetxController {
  final RxList<ProductModel> products = <ProductModel>[].obs;
  final RxBool isLoading = true.obs;
  final RxBool hasMore = true.obs;
  /// Giữ lỗi tải riêng với trường hợp cửa hàng trống.
  final RxBool loadError = false.obs;
  int page = 0;
  final int pageSize = 2;
  int _requestId = 0;

  @override
  void onInit() {
    fetchProducts();
    super.onInit();
  }

  Future<void> fetchProducts({bool loadMore = false}) async {
    if (loadMore && (isLoading.value || !hasMore.value)) return;
    final req = ++_requestId;
    isLoading.value = true;
    if (!loadMore) {
      products.clear();
      page = 0;
      hasMore.value = true;
    }

    loadError.value = false;
    try {
      final start = page * pageSize;
      final end = start + pageSize - 1;

      final response = await Supabase.instance.client
          .from('products')
          .select('*,product_variations(*),brands(*)')
          .eq('is_active', true)
          .order('created_at', ascending: false)
          // Sắp xếp thêm theo ID để phân trang ổn định khi nhiều sản phẩm có cùng `created_at`.
          .order('id', ascending: false)
          .range(start, end);

      if (req != _requestId) return;

      if (response.isEmpty) {
        hasMore.value = false;
        isLoading.value = false;
        return;
      }

      final newProducts =
          response.map((json) => ProductModel.fromJson(json)).toList();

      if (loadMore) {
        products.addAll(newProducts);
      } else {
        products.assignAll(newProducts);
      }

      if (newProducts.length < pageSize) {
        hasMore.value = false;
      }

      page += 1;
      isLoading.value = false;
    } catch (e) {
      if (req != _requestId) return;
      debugPrint("Error fetching products: $e");
      loadError.value = true;
      isLoading.value = false;
    }
  }
}
