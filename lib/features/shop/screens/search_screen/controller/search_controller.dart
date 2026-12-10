
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProductSearchController extends GetxController {
  final searchText = ''.obs;
  final RxList<ProductModel> searchResults = <ProductModel>[].obs;
  final RxBool isLoading = false.obs;

  final selectedCategory = ''.obs;
  final selectedBrand = ''.obs;
  final RangeValues priceRange = const RangeValues(0, 10000);

  /// Đánh số lượt tìm để chỉ phản hồi mới nhất được ghi kết quả.
  int _luotTim = 0;

  /// Chờ ngừng gõ để gom các lần nhập thành một truy vấn.
  Timer? _hoanTim;

  /// Giữ lỗi để màn hình hiện được lý do tải thất bại.
  final loiTimKiem = RxnString();

  /// Bỏ kết quả cũ ngay khi tiêu chí thay đổi, kể cả lúc đang chờ người dùng ngừng gõ.
  void _boKetQuaDangBay() => _luotTim++;

  void updateSearch(String query) {
    searchText.value = query;
    _boKetQuaDangBay();
    _hoanTim?.cancel();
    if (query.trim().isEmpty &&
        selectedCategory.value.isEmpty &&
        selectedBrand.value.isEmpty) {
      searchResults.clear();
      loiTimKiem.value = null;
      isLoading.value = false;
      return;
    }
    _hoanTim = Timer(const Duration(milliseconds: 300), fetchSearchResults);
  }

  @override
  void onClose() {
    _hoanTim?.cancel();
    super.onClose();
  }

  void updateFilters({String? category, String? brand}) {
    if (category != null) {
      selectedCategory.value = category;
    }

    if (brand != null) {
      selectedBrand.value = brand;
    }

    // Đổi bộ lọc thì hủy lượt nhập đang chờ và bỏ phản hồi của lượt cũ.
    _hoanTim?.cancel();
    _boKetQuaDangBay();
    fetchSearchResults();
  }

  Future<void> fetchSearchResults() async {
    final luotNay = ++_luotTim;
    isLoading.value = true;
    loiTimKiem.value = null;

    try {
      final client = Supabase.instance.client;
      final category = selectedCategory.value;
      final brand = selectedBrand.value;
      final products = client.from('products');
      var query = switch ((category.isNotEmpty, brand.isNotEmpty)) {
        (true, true) => products.select(
          '*,product_variations(*),categories!inner(name),brands!inner(*)',
        ),
        (true, false) => products.select(
          '*,product_variations(*),categories!inner(name),brands(*)',
        ),
        (false, true) => products.select(
          '*,product_variations(*),brands!inner(*)',
        ),
        (false, false) => products.select('*,product_variations(*),brands(*)'),
      };
      query = query.eq('is_active', true);

      // Tìm cả tên và mô tả vì gợi ý như vani hay cà phê nằm trong phần mùi hương.
      // Bỏ ký tự đặc biệt để từ khóa không làm hỏng bộ lọc `or()` của PostgREST.
      final tuKhoa =
          searchText.value.replaceAll(RegExp(r'[,()%*_\\]'), ' ').trim();
      if (tuKhoa.isNotEmpty) {
        query = query.or('title.ilike.%$tuKhoa%,description.ilike.%$tuKhoa%');
      }

      if (category.isNotEmpty) query = query.eq('categories.name', category);
      if (brand.isNotEmpty) query = query.eq('brands.name', brand);

      final data = await query.limit(20);

      final results =
          (data as List).map((json) => ProductModel.fromJson(json)).toList();

      if (luotNay != _luotTim) return;
      searchResults.assignAll(results);
    } catch (e) {
      if (luotNay != _luotTim) return;
      loiTimKiem.value =
          'Không tải được kết quả tìm kiếm. Kiểm tra mạng rồi thử lại.';
    } finally {
      // Chỉ lượt tìm mới nhất được tắt chỉ báo tải.
      if (luotNay == _luotTim) isLoading.value = false;
    }
  }

  final RxList<String> categories = <String>[].obs;

  Future<void> fetchCategories() async {
    try {
      final data = await Supabase.instance.client
          .from('categories')
          .select('name, products!inner(id)')
          .eq('products.is_active', true);

      final List<String> fetchedCategories =
          (data as List).map((e) => e['name'].toString()).toSet().toList();

      categories.assignAll(fetchedCategories);
    } catch (e) {
      print('Error fetching categories: $e');
    }
  }

  final RxList<String> brands = <String>[].obs;

  Future<void> fetchBrands() async {
    try {
      final data = await Supabase.instance.client
          .from('brands')
          .select('name, products!inner(id)')
          .eq('products.is_active', true);

      final List<String> fetchedBrands =
          (data as List).map((e) => e['name'].toString()).toSet().toList();

      brands.assignAll(fetchedBrands);
    } catch (e) {
      print('Error fetching brands: $e');
    }
  }
}
