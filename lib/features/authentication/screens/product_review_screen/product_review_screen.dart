import 'package:flutter/material.dart';
import 'package:online_shop/features/shop/products/widgets/product_reviews/controller/review_controller.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';
import 'widgets/product_review_input.dart';

class ProductReviewScreen extends StatefulWidget {
  const ProductReviewScreen({super.key, required this.orderModel});
  final OrderModel orderModel;

  @override
  State<ProductReviewScreen> createState() => _ProductReviewScreenState();
}

class _ProductReviewScreenState extends State<ProductReviewScreen> {
  final _controller = ReviewController();
  final _submitted = <String>{};
  late final _products = {
    for (final row in widget.orderModel.products.whereType<Map>())
      if (row['id'] != null) row['id'].toString(): row['title']?.toString() ?? '',
  };
  late final _reviewed = {
    for (final id in _products.keys) id: _controller.hasReviewed(id),
  };

  @override
  Widget build(BuildContext context) {
    final order = widget.orderModel;
    final eligible = order.orderStatus == 'delivered' || order.orderStatus == 'completed';
    return Scaffold(
      appBar: AppBar(title: Text(order.orderID ?? 'Đánh giá đơn hàng')),
      body: !eligible || _products.isEmpty
          ? const Center(child: Text('Chỉ có thể đánh giá sản phẩm trong đơn đã nhận.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final item in _products.entries)
                  ListTile(
                    title: Text(item.value),
                    subtitle: FutureBuilder<bool>(
                      future: _reviewed[item.key],
                      builder: (context, snapshot) {
                        if (snapshot.hasError) return const Text('Không thể tải trạng thái đánh giá.');
                        if (!snapshot.hasData) return const LinearProgressIndicator();
                        if (snapshot.data == true || _submitted.contains(item.key)) {
                          return const Text('Bạn đã đánh giá sản phẩm này.');
                        }
                        return ProductReviewInput(
                          productID: item.key,
                          orderID: order.orderID,
                          onSubmitted: () => setState(() => _submitted.add(item.key)),
                        );
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}
