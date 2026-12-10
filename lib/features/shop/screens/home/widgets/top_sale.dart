import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/circular_container.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/products/product_card_top_sale.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:carousel_slider/carousel_slider.dart';

// Giữ chỉ số trang riêng để dải ảnh khác không làm lệch dấu chỉ trang.
class TTopSale extends StatefulWidget {
  const TTopSale({super.key, required this.banners});

  final List<String> banners;

  @override
  State<TTopSale> createState() => _TTopSaleState();
}

class _TTopSaleState extends State<TTopSale> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant TTopSale oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Danh sách ngắn lại thì chỉ số cũ có thể trỏ ra ngoài biên.
    if (_index >= widget.banners.length) _index = 0;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.banners.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        CarouselSlider(
          options: CarouselOptions(
            autoPlay: widget.banners.length > 1,
            reverse: true,
            autoPlayInterval: const Duration(seconds: 4),
            viewportFraction: 2,
            onPageChanged: (index, _) => setState(() => _index = index),
          ),
          items: widget.banners.map((url) => const TProductCardTopSale()).toList(),
        ),
        const SizedBox(height: TSizes.spaceBetwwenItems),
        if (widget.banners.length > 1)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < widget.banners.length; i++)
                TCircularContainer(
                  width: 20,
                  height: 4,
                  margin: const EdgeInsets.only(right: 10),
                  backgroundColor: _index == i ? Colors.blue : Colors.grey,
                ),
            ],
          ),
      ],
    );
  }
}
