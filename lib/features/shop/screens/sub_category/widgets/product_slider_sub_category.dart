import 'package:flutter/material.dart';
import 'package:online_shop/utils/repository/product_model/attributes_model.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:online_shop/utils/repository/product_model/variation_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/common/widgets/app/app_shop_card.dart';
import 'package:online_shop/utils/constants/sizes.dart';

class TProductSliderSubCategory extends StatefulWidget {
  const TProductSliderSubCategory({
    super.key,
    this.discount = false,
    this.topRated = false,
    this.freeDelivery = false,
    this.newArrival = false,
    this.rated = false,
    this.variation = false,
    this.varText = '1',
    this.reverse = false,
    required this.categoryID,
  });

  final bool discount, topRated, freeDelivery, newArrival, rated, variation;
  final bool reverse;
  final String varText, categoryID;

  @override
  State<TProductSliderSubCategory> createState() => _TProductSliderSubCategoryState();
}

class _TProductSliderSubCategoryState extends State<TProductSliderSubCategory> {
  final supabase = Supabase.instance.client;
  List<ProductModel> productModels = [];

  List<Map<String, dynamic>> products = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchProductByCateogry(widget.categoryID);
  }

  Future<void> fetchProductByCateogry(String categoryID) async {
    try {
      final response = await supabase
          .from('products')
          .select('*,product_variations(*),brands(*)')
          .eq('category_id', categoryID)
          .eq('is_active', true);
      final models = List<Map<String, dynamic>>.from(response)
          .map(ProductModel.fromJson)
          .toList();
      // Khách rời màn trước khi Supabase trả lời: không setState sau dispose.
      if (!mounted) return;
      setState(() {
        productModels = models;
        isLoading = false;
      });
    } catch (e) {
      debugPrint('Error fetching products: $e');
      if (mounted) setState(() => isLoading = false);
    }
  }
List<ProductVariantionsModel> parseVariations(dynamic variationsRaw) {
  if (variationsRaw == null) return [];
  if (variationsRaw is List<dynamic>) {
    return variationsRaw
        .map((v) => ProductVariantionsModel.fromJson(v as Map<String, dynamic>))
        .toList();
  }
  return [];
}

List<ProductAttributeModel> parseAttributes(dynamic attributesRaw) {
  if (attributesRaw == null) return [];
  if (attributesRaw is List<dynamic>) {
    return attributesRaw
        .map((a) => ProductAttributeModel.fromJson(a as Map<String, dynamic>))
        .toList();
  }
  return [];
}
@override
Widget build(BuildContext context) {
  final height = AppShopStrip.height(context);

  if (isLoading) {
    return SizedBox(
      height: height,
      child: const Center(child: CircularProgressIndicator()),
    );
  }

  if (productModels.isEmpty) {
    return SizedBox(
      height: height,
      child: const Center(child: Text("Chưa tìm thấy sản phẩm.")),
    );
  }

  return SizedBox(
    height: height,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: TSizes.defaultSpace / 2),
      itemCount: productModels.length,
      separatorBuilder: (_, __) => const SizedBox(width: 12),
      itemBuilder: (context, index) => SizedBox(
        width: AppShopStrip.cardWidth,
        child: AppShopCard(product: productModels[index]),
      ),
    ),
  );
}

}
