import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/t_promo_slider.dart';

class TSubBannerSlider extends StatelessWidget {
  const TSubBannerSlider({super.key, this.isPadding = true, required this.location});

  final bool? isPadding;
  final String location;

  @override
  Widget build(BuildContext context) => TPromoSlider(isPadding: isPadding, position: location);
}
