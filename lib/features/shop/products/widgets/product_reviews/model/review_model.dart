class ReviewModel {
  final String? reviewID;
  final String? userID;
  final double? ratingPoint;
  final String? productID;
  final String? reviewText;
  final DateTime? timestamp;
  final String? orderID;

  ReviewModel({
    required this.reviewID,
    required this.userID,
    required this.ratingPoint,
    required this.productID,
    required this.reviewText,
    required this.timestamp,
    required this.orderID,
  });

  factory ReviewModel.fromJson(Map<String, dynamic> json) {
    return ReviewModel(
      reviewID: json['id']?.toString(),
      userID: json['user_id']?.toString(),
      ratingPoint: (json['rating'] as num?)?.toDouble(),
      productID: json['product_id']?.toString(),
      reviewText: json['comment'],
      timestamp: DateTime.tryParse(json['created_at'] ?? ''),
      orderID: json['order_id']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'reviewID': reviewID,
      'userID': userID,
      'ratingPoint': ratingPoint,
      'productID': productID,
      'reviewText': reviewText,
      'timestamp': timestamp?.toIso8601String(),
      'orderID': orderID,
    };
  }
}
