import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/circular_container.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/rounded_container.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/t_rounded_image.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:online_shop/utils/helpers/helper_function.dart';

class TProductSlider extends StatefulWidget {
  const TProductSlider({
    super.key,
    this.isPadding = true,
    required this.images,
  });

  final bool? isPadding;
  final List<String> images;

  @override
  State<TProductSlider> createState() => _TProductSliderState();
}

class _TProductSliderState extends State<TProductSlider> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant TProductSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.images.length) _index = 0;
  }

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunction.isDarkMode(context);

    if (widget.images.isEmpty) {
      return const Center(child: Text('Chưa có ảnh sản phẩm'));
    }

    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Column(
        children: [
          TRoundedContainer(
            showBorder: true,
            padding: widget.isPadding == true ? EdgeInsets.all(TSizes.sm) : null,
            backgroundColor: dark
                ? Colors.white.withOpacity(0.05)
                : Colors.white.withOpacity(0.05),
            borderColor: dark
                ? Colors.grey.withOpacity(0.5)
                : TColors.grey.withOpacity(0.5),
            child: CarouselSlider(
              options: CarouselOptions(
                autoPlay: widget.images.length > 1,
                autoPlayInterval: const Duration(seconds: 3),
                viewportFraction: 1,
                onPageChanged: (index, _) => setState(() => _index = index),
              ),
              items: widget.images.map((imageItem) {
                return TRoundedImage(
                  imageUrl: imageItem,
                  borderRadius: 15,
                  width: widget.isPadding == true ? null : double.infinity,
                  // Giữ trọn ảnh để không cắt mất chi tiết sản phẩm.
                  fit: BoxFit.contain,
                  isNetworkImage: true,
                  backgroundColor: Colors.transparent,
                  applyImageRadius: false,
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: TSizes.spaceBetwwenItems),
          if (widget.images.length > 1)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: List.generate(
                widget.images.length,
                (i) => TCircularContainer(
                  width: 20,
                  height: 4,
                  backgroundColor:
                      _index == i ? TColors.primary : Colors.grey,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
