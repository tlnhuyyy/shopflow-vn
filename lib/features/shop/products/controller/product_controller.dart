import 'dart:convert';

import 'package:get/get.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProductController extends GetxController {
  static ProductController get instance => Get.find();

  Future<void> savetoWhislist(ProductModel products, String productId) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = jsonEncode(products);
    await prefs.setString('productId', jsonString);
  }
  Future<List<ProductModel>> getAddresses(String productId) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('productId');
    if (jsonString == null) return [];
    final List decoded = jsonDecode(jsonString);
    return decoded.map((json) => ProductModel.fromJson(json)).toList();
  }

  Future<List<String>> fetchAllProductImages(String productId) async {
    final data = await Supabase.instance.client.from('products').select()
        .eq('id', productId).single();
    final thumbnail = (data['thumbnail_url'] ?? data['thumbnail'])?.toString();
    final rawImages = data['images'];
    dynamic images = rawImages;
    if (rawImages is String) {
      try {
        images = jsonDecode(rawImages);
      } catch (_) {
        images = const [];
      }
    }
    // Bỏ ảnh trùng nhưng giữ thứ tự và ưu tiên ảnh đại diện đứng đầu.
    final ketQua = <String>[];
    for (final url in [
      if (thumbnail != null) thumbnail,
      if (images is List) ...images.whereType<String>(),
    ]) {
      if (url.isNotEmpty && !ketQua.contains(url)) ketQua.add(url);
    }
    return ketQua;
  }

  Future<List<String>> fetchPromoImagesFromSupabase(String productId) =>
      fetchAllProductImages(productId);
}
