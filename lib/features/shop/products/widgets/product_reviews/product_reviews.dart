import 'package:flutter/material.dart';
import 'package:online_shop/features/authentication/screens/product_review_screen/widgets/product_review_input.dart';
import 'package:online_shop/utils/formatters/vnd.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'controller/review_controller.dart';
import 'model/review_model.dart';
import 'overall_product_rating.dart';

class ProductReviewsScreen extends StatefulWidget {
  const ProductReviewsScreen({super.key, this.productID, required this.isApprovedReview});

  final String? productID;
  final bool isApprovedReview;

  @override
  State<ProductReviewsScreen> createState() => _ProductReviewsScreenState();
}

class _ProductReviewsScreenState extends State<ProductReviewsScreen> {
  final _controller = ReviewController();
  late Future<(List<ReviewModel>, Map<String, dynamic>?, bool)> _data = _load();

  Future<(List<ReviewModel>, Map<String, dynamic>?, bool)> _load() async {
    final id = widget.productID;
    if (id == null) return (<ReviewModel>[], null, false);
    return (await _controller.fetchReviews(id), await _controller.fetchSummary(id), await _controller.hasReviewed(id));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đánh giá sản phẩm')),
    body: FutureBuilder<(List<ReviewModel>, Map<String, dynamic>?, bool)>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() => _data = _load()),
              child: const Text('Tải lại đánh giá'),
            ),
          );
        }
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final (reviews, summary, reviewed) = snapshot.data!;
        final rating =
            double.tryParse((summary?['rating_avg'] ?? '').toString()) ?? 0;
        final count = readVnd(summary?['rating_count']) ?? 0;
        final id = widget.productID;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TOverallProductRating(reviews: reviews, averageRating: rating, totalReviews: count),
            if (reviewed)
              const Text('Bạn đã đánh giá sản phẩm này.')
            else if (widget.isApprovedReview)
              const Text('Dùng mã QR trên đơn đã nhận để đánh giá sản phẩm.')
            else if (id != null && Supabase.instance.client.auth.currentUser != null)
              ProductReviewInput(productID: id, onSubmitted: () => setState(() => _data = _load())),
            for (final review in reviews)
              ListTile(
                title: Text('${(review.ratingPoint ?? 0).toStringAsFixed(0)}/5'),
                subtitle: Text(review.reviewText ?? ''),
              ),
          ],
        );
      },
    ),
  );
}
