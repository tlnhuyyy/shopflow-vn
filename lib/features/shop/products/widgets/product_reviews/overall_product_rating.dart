import 'package:flutter/material.dart';
import 'package:online_shop/features/shop/products/widgets/product_reviews/t_rating_bar.dart';
import 'package:online_shop/features/shop/products/widgets/product_reviews/model/review_model.dart';
class TOverallProductRating extends StatelessWidget {
  final List<ReviewModel> reviews;

  const TOverallProductRating({super.key, required this.reviews, required this.averageRating, required this.totalReviews});
  final double averageRating;
  final int totalReviews;

  @override
  Widget build(BuildContext context) {
    if (reviews.isEmpty) {
      return const Text("Chưa có đánh giá.");
    }

    final ratingCounts = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0};

    for (var review in reviews) {
      final rating = (review.ratingPoint ?? 0).round();
      if (rating >= 1 && rating <= 5) {
        ratingCounts[rating] = ratingCounts[rating]! + 1;
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              averageRating.toStringAsFixed(1),
              style: Theme.of(context).textTheme.displayLarge,
            ),
          ),
        ),
        Expanded(
          flex: 7,
          child: Column(
            children: List.generate(5, (index) {
              final star = 5 - index;
              final count = ratingCounts[star]!;
              final denom = totalReviews > 0 ? totalReviews : reviews.length;
              final value =
                  denom > 0 ? (count / denom).clamp(0.0, 1.0) : 0.0;
              return TRatingProgressBar(
                text: '$star',
                value: value,
              );
            }),
          ),
        ),
      ],
    );
  }
}
