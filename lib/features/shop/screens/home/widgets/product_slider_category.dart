import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_shop_card.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TProductSliderCategory extends StatefulWidget {
  const TProductSliderCategory({
    super.key,
    this.discount = false,
    this.topRated = false,
    this.freeDelivery = false,
    this.newArrival = false,
    this.rated = false,
    this.variation = false,
    this.varText = '1',
    this.reverse = false,
    this.tabId,
  });

  final bool discount, topRated, freeDelivery, newArrival, rated, variation;
  final bool reverse;
  final String? varText, tabId;

  @override
  State<TProductSliderCategory> createState() => _TProductSliderCategoryState();
}

class _TProductSliderCategoryState extends State<TProductSliderCategory> {
  final supabase = Supabase.instance.client;

  List<ProductModel> productModels = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchProducts();
  }

  Future<void> fetchProducts() async {
    try {
      var query = supabase.from('products').select('*,product_variations(*),brands(*)').eq('is_active', true);
      if (widget.discount) query = query.not('sale_price_vnd', 'is', null);
      final tab = widget.tabId;
      if (tab != null) {
        final categories = await supabase.from('tab_categories').select('category_id').eq('tab_id', tab);
        if (!mounted) return;
        final ids = categories.map((row) => row['category_id']).toList();
        if (ids.isEmpty) {
          setState(() {
            productModels = [];
            isLoading = false;
          });
          return;
        }
        query = query.inFilter('category_id', ids);
      }
      final rawList = await (widget.newArrival || widget.topRated
          ? query.order(widget.topRated ? 'rating_avg' : 'created_at', ascending: false)
          : query.order('id'));

      if (!mounted) return;
      setState(() {
        productModels = rawList.map((map) => ProductModel.fromJson(map)).toList();
        isLoading = false;
      });
    } catch (e) {
      print("Error fetching products: $e");
      if (mounted) setState(() => isLoading = false);
    }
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

    // Để khách cuộn tay và có thời gian đọc giá.
    return SizedBox(
      height: AppShopStrip.height(context),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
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
