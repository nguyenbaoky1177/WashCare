import 'package:flutter/foundation.dart';

import '../models/review_model.dart';
import 'api_client.dart';
import 'order_service.dart';

class ReviewService {
  static Future<ReviewModel?> getReviewForOrder(int orderId) async {
    try {
      final order = await OrderService.getOrderDetail(orderId);
      if (order == null || order.rating == null) return null;
      return ReviewModel(
        orderId: order.id,
        userId: ApiClient.instance.currentUser?.id ?? '',
        rating: order.rating!,
        comment: order.reviewNote ?? '',
        createdAt: order.createdAt ?? DateTime.now(),
      );
    } catch (error) {
      debugPrint('Review fetch failed: $error');
      return null;
    }
  }

  /// Trả về null nếu lưu được, ngược lại là câu lỗi để hiện cho khách.
  static Future<String?> saveReview(ReviewModel review) async {
    try {
      await ApiClient.instance.post(
        '/orders/${review.orderId}/review',
        body: {'rating': review.rating, 'note': review.comment},
      );
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  static Future<Map<int, ReviewModel>> getAllReviews() async {
    try {
      final orders = await OrderService.getOrders();
      final uid = ApiClient.instance.currentUser?.id ?? '';
      return {
        for (final o in orders)
          if (o.rating != null)
            o.id: ReviewModel(
              orderId: o.id,
              userId: uid,
              rating: o.rating!,
              comment: o.reviewNote ?? '',
              createdAt: o.createdAt ?? DateTime.now(),
            ),
      };
    } catch (error) {
      debugPrint('Review list failed: $error');
      return {};
    }
  }

  static Future<double> getAverageRating() async {
    final reviews = await getAllReviews();
    if (reviews.isEmpty) return 0;
    final sum = reviews.values.fold<int>(0, (s, r) => s + r.rating);
    return sum / reviews.length;
  }
}
