import 'package:flutter/material.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';

class TRatingAndShare extends StatelessWidget {
  const TRatingAndShare({
    super.key,
    required this.productModel,
    required this.rating,
  });

  final ProductModel productModel;
  final String rating;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Iconsax.star, color: Colors.amber, size: 24),
        const SizedBox(width: TSizes.spaceBetwwenItems / 4),
        Text(rating),
        const Icon(Iconsax.arrow_right_3_copy, color: Colors.amber, size: 20),
        Flexible(
          child: Text(
            '${productModel.ratingCount} đánh giá',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
