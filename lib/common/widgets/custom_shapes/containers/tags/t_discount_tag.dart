import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/rounded_container.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/sizes.dart';
class TDiscountTag extends StatelessWidget {
  const TDiscountTag({
    super.key, required this.discount,
  });

  final String discount;

  @override
  Widget build(BuildContext context) {
    return TRoundedContainer(
      radius: TSizes.sm,
      backgroundColor: TColors.secondary.withOpacity(0.85),
      padding: const EdgeInsets.symmetric(
        horizontal: TSizes.sm,
        vertical: TSizes.xs,
      ),
      child: Text(
        discount,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelMedium!
            .apply(color: Colors.black),
      ),
    );
  }
}