import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/products/product_card_horizontal.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';

class TProductSliderHorizontal extends StatelessWidget {
  const TProductSliderHorizontal({
    super.key, this.discount = false, this.topRated = false, this.freeDelivery = false, this.newArrival = false, this.rated = false, this.variation = false, this.varText = '1',
  });

  final bool discount, topRated, freeDelivery, newArrival, rated, variation;
  final String varText;

  static const categories = [
    {'image': TImages.productImage5, 'varText': '256 GB','price': 20000,'brandImage': TImages.asus_logo_icon ,'brand': 'ROG' ,'title': 'Apple iPhone 13'},
    {'image': TImages.productImage6, 'varText': '50 M','price': 90000,'brandImage': TImages.samsung_logo ,'brand': 'Samsung' ,'title': 'Samsung Galaxy Watch 5 Pro'},
    {'image': TImages.productImage1, 'varText': '13','price': 599000,'brandImage': TImages.apple_logo_icon ,'brand': 'Apple' ,'title': 'Apple Macbook Air M3'},
    {'image': TImages.productImage4, 'varText': '1TB NVME','price': 550000,'brandImage': TImages.asus_logo_icon ,'brand': 'Asus' ,'title': 'Asus Zenbook Duo'},
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: discount ? 160 : 140,
       child: ListView.builder(
        shrinkWrap: true,
        itemCount: categories.length,
        physics: AlwaysScrollableScrollPhysics(),
        scrollDirection: Axis.horizontal,
        itemBuilder: (_, index) {
          final category = categories[index];
          return Padding(
              padding: const EdgeInsets.only(left: TSizes.defaultSpace),
              child: TProductCardHorizontal(
                image: category['image'] as String,
                productName: category['title'] as String,
                brand: category['brand'] as String,
                discount: discount,
                topRated: topRated,
                newArrival: newArrival,
                brandImage: category['brandImage'] as String,
                price: category['price'] as int,
                rated: rated,
                variation: variation,
                varText: category['varText'] as String,
              
              ),
          );
        }
      ),
    );
  }
}