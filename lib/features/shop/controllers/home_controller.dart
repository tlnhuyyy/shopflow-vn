import 'package:get/get.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/utils/helpers/models/banner_model.dart';

class HomeController extends GetxController {
  static HomeController get instance => Get.find();

  final client = Supabase.instance.client;

  // Mỗi dải ảnh giữ vị trí riêng để các dải có độ dài khác nhau hiện đúng dấu chỉ trang.

  Future<List<BannerModel>> fetchBanners(String position) async {
    final rows = await client.from('banners').select()
        .eq('position', position).eq('is_active', true)
        .order('sort_order').order('id');
    return rows.map(BannerModel.fromJson).toList();
  }

  Future<ProductModel?> fetchProductById(String productId) async {
    final row = await client.from('products')
        .select('*,product_variations(*),brands(*)')
        .eq('is_active', true).eq('id', productId).maybeSingle();
    return row == null ? null : ProductModel.fromJson(row);
  }
}
