import 'package:get/get.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OrderController extends GetxController {
  final orders = <OrderModel>[].obs;
  final error = RxnString();
  final loading = false.obs;
  final _client = Supabase.instance.client;
  int _request = 0;

  Future<void> fetchOrders() async {
    final request = ++_request;
    final user = _client.auth.currentUser;
    orders.clear();
    if (user == null) {
      error.value = 'Vui lòng đăng nhập để xem đơn hàng.';
      loading.value = false;
      return;
    }
    loading.value = true;
    error.value = null;
    try {
      final rows = await _client.from('orders').select().eq('user_id', user.id)
          .order('created_at', ascending: false);
      if (_request == request && _client.auth.currentUser?.id == user.id) {
        orders.assignAll(rows.map(OrderModel.fromJson));
      }
    } catch (_) {
      if (_request == request) error.value = 'Không thể tải đơn hàng.';
    } finally {
      if (_request == request) loading.value = false;
    }
  }
}
