import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:online_shop/features/shop/screens/sub_category/widgets/brand_slider.dart';
import 'package:online_shop/features/shop/screens/sub_category/widgets/product_slider_sub_category.dart';
import 'package:online_shop/features/shop/screens/sub_category/widgets/related_category.dart';
import 'package:online_shop/features/shop/screens/sub_category/widgets/sub_banner.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:get/get.dart';
import 'package:online_shop/utils/helpers/helper_function.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SubCategoriesScreen extends StatefulWidget {
  const SubCategoriesScreen({
    super.key,
    required this.text,
    required this.image,
    this.categoryID,
    this.tabID,
  });

  final String text, image;
  final String? categoryID, tabID;

  @override
  State<SubCategoriesScreen> createState() => _SubCategoriesScreenState();
}

class _SubCategoriesScreenState extends State<SubCategoriesScreen> {
  Future<List<Map<String, dynamic>>>? _brandsFuture;
  Future<List<Map<String, dynamic>>>? _relatedFuture;

  @override
  void initState() {
    super.initState();
    _initFutures();
  }

  @override
  void didUpdateWidget(covariant SubCategoriesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryID != widget.categoryID ||
        oldWidget.tabID != widget.tabID) {
      _initFutures();
    }
  }

  void _initFutures() {
    final categoryID = widget.categoryID;
    final tabID = widget.tabID;
    _brandsFuture =
        categoryID == null || categoryID.isEmpty
            ? null
            : Supabase.instance.client
                .from('brands')
                .select('id,name,logo_url,products!inner(category_id)')
                .eq('products.category_id', categoryID)
                .then((rows) => List<Map<String, dynamic>>.from(rows));
    _relatedFuture =
        tabID == null || tabID.isEmpty
            ? null
            : Supabase.instance.client
                .from('tab_categories')
                .select('tab_id,categories!inner(id,name,image_url)')
                .eq('tab_id', tabID)
                .order('sort_order')
                .then((rows) => List<Map<String, dynamic>>.from(rows));
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunction.isDarkMode(context);
    final categoryID = widget.categoryID;
    final imageUrl = widget.image.trim();
    final imageWidth = MediaQuery.of(context).size.width * 0.4;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            focal: const Alignment(0.5, 0.4),
            radius: 2,
            colors: [
              TColors.primary.withOpacity(0.5),
              TColors.accent.withOpacity(dark ? 0.5 : 0.4),
              TColors.primary.withOpacity(dark ? 0.1 : 0.01),
              (dark ? Colors.black : Colors.white).withOpacity(0.1),
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: TSizes.sm),
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Get.back(),
                      icon: const Icon(Iconsax.arrow_left_2_copy),
                    ),
                  ],
                ),
                const SizedBox(height: TSizes.spaceBetwwenItems),
                if (imageUrl.isNotEmpty)
                  FadeInImage(
                    fit: BoxFit.cover,
                    image: NetworkImage(imageUrl),
                    width: imageWidth,
                    placeholder: const AssetImage(TImages.placeholder_image),
                    imageErrorBuilder:
                        (context, error, stackTrace) => Icon(
                          Icons.image_outlined,
                          size: 48,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  )
                else
                  Icon(
                    Icons.category_outlined,
                    size: 56,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                const SizedBox(height: TSizes.spaceBetwwenItems),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: TSizes.lg),
                  child: Text(
                    widget.text,
                    style: Theme.of(context).textTheme.headlineMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: TSizes.spaceBetwwenSections),

                if (categoryID case final id?) TSubBannerSlider(location: id),
                const SizedBox(height: TSizes.spaceBetwwenSections),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: TSizes.lg),
                      child: Text(
                        'Thương hiệu gợi ý',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: TSizes.spaceBetwwenItems),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _brandsFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }

                        if (snapshot.hasError) {
                          return const Center(child: Text('Không thể tải thương hiệu'));
                        }

                        if (!snapshot.hasData || snapshot.data!.isEmpty) {
                          return const Center(child: Text("Chưa có thương hiệu"));
                        }

                        final categories = snapshot.data!;
                        return TBrandSlider(dataList: categories, categoryName: widget.text);
                      },
                    ),
                  ],
                ),

                const SizedBox(height: TSizes.spaceBetwwenSections),

                if (categoryID case final id?) TProductSliderSubCategory(categoryID: id),

                const SizedBox(height: TSizes.spaceBetwwenSections),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: TSizes.lg),
                      child: Text(
                        'Danh mục liên quan',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: TSizes.spaceBetwwenItems),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _relatedFuture,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }

                        if (snapshot.hasError) {
                          return const Center(child: Text('Không thể tải danh mục liên quan'));
                        }

                        if (!snapshot.hasData || snapshot.data!.isEmpty) {
                          return const Center(child: Text("Chưa có danh mục"));
                        }

                        final filteredCategories =
                            snapshot.data!.map((row) => {
                              ...(row['categories'] as Map<String, dynamic>),
                              'tab_id': row['tab_id'],
                            }).where((category) {
                              return category['id'].toString() != categoryID;
                            }).toList();

                        if (filteredCategories.isEmpty) {
                          return const Center(child: Text("Chưa có danh mục"));
                        }

                        return TRelatedCategory(dataList: filteredCategories);
                      },
                    ),
                  ],
                ),

                const SizedBox(height: TSizes.spaceBetwwenSections),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
