import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:online_shop/features/shop/products/widgets/product_reviews/controller/review_controller.dart';

class ProductReviewInput extends StatefulWidget {
  const ProductReviewInput({super.key, required this.productID, this.orderID, required this.onSubmitted});

  final String productID;
  final String? orderID;
  final VoidCallback onSubmitted;

  @override
  State<ProductReviewInput> createState() => _ProductReviewInputState();
}

class _ProductReviewInputState extends State<ProductReviewInput> {
  final _controller = ReviewController();
  final _comment = TextEditingController();
  int _rating = 5;
  bool _saving = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_comment.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nhập nội dung đánh giá.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _controller.submit(widget.productID, _rating, _comment.text, widget.orderID);
      if (!mounted) return;
      _comment.clear();
      widget.onSubmitted();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã gửi đánh giá.')));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ReviewController.errorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RatingBar.builder(
        initialRating: 5,
        minRating: 1,
        itemBuilder: (_, __) => const Icon(Icons.star, color: Colors.amber),
        onRatingUpdate: (rating) => _rating = rating.round(),
        ignoreGestures: _saving,
      ),
      TextField(
        controller: _comment,
        enabled: !_saving,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'Nội dung đánh giá'),
      ),
      FilledButton(onPressed: _saving ? null : _submit, child: const Text('Gửi đánh giá')),
    ],
  );
}
