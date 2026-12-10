import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../model/review_model.dart';

class ReviewController extends GetxController {
  final _client = Supabase.instance.client;

  Future<List<ReviewModel>> fetchReviews(String productId) async {
    final rows = await _client.from('reviews')
        .select('id,product_id,rating,comment,created_at')
        .eq('product_id', productId).order('created_at', ascending: false);
    return rows.map(ReviewModel.fromJson).toList();
  }

  Future<Map<String, dynamic>?> fetchSummary(String productId) =>
      _client.from('products').select('rating_avg,rating_count')
          .eq('id', productId).maybeSingle();

  Future<bool> hasReviewed(String productId) async {
    if (_client.auth.currentUser == null) return false;
    return await _client.rpc('has_product_review', params: {'p_product_id': productId}) == true;
  }

  Future<void> submit(String productId, int rating, String comment, String? orderCode) async {
    await _client.rpc('submit_product_review', params: {
      'p_product_id': productId,
      'p_rating': rating,
      'p_comment': comment,
      'p_order_code': orderCode,
    });
  }

  static String errorMessage(Object error) {
    if (error is PostgrestException) {
      if (error.code == '23505') return 'Bạn đã đánh giá sản phẩm này.';
      return switch (error.message) {
        'UNAUTHENTICATED' => 'Vui lòng đăng nhập để đánh giá.',
        'REVIEW_PURCHASE_REQUIRED' => 'Bạn cần dùng mã đơn đã nhận có sản phẩm này.',
        'REVIEWS_DISABLED' => 'Cửa hàng hiện đã tắt tính năng đánh giá.',
        'PRODUCT_UNAVAILABLE' => 'Sản phẩm hiện không còn bán.',
        'INVALID_REVIEW' => 'Vui lòng chọn số sao và nhập nội dung đánh giá.',
        _ => 'Không thể gửi đánh giá. Vui lòng thử lại.',
      };
    }
    return 'Không thể gửi đánh giá. Vui lòng thử lại.';
  }
}
