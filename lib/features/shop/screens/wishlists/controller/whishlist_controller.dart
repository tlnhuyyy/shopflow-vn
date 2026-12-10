import 'dart:async';

import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class WishlistController extends GetxController {
  final _storage = GetStorage();
  final _client = Supabase.instance.client;
  final wishlist = <ProductModel>[].obs;
  StreamSubscription<AuthState>? _auth;
  Future<void> _tail = Future<void>.value();
  String? _userId;

  static const _storageKey = 'wishlist';
  static const _networkTimeout = Duration(seconds: 10);

  @override
  void onInit() {
    super.onInit();
    _auth = _client.auth.onAuthStateChange.listen((_) {
      if (_userId != _client.auth.currentUser?.id) _syncAccount();
    }, onError: (Object _) {});
    _syncAccount();
  }

  @override
  void onClose() {
    _auth?.cancel();
    super.onClose();
  }

  void _syncAccount() {
    _userId = _client.auth.currentUser?.id;
    final state = _readState();
    wishlist.value = _products(_account(state, _userId)['items']);
    unawaited(loadWishlist());
  }

  Future<void> loadWishlist() {
    final userId = _client.auth.currentUser?.id;
    return _enqueue(userId, () async {
      if (userId == null) return;
      final state = _readState();
      final account = _account(state, userId);
      final items = {
        for (final product in _products(account['items'])) product.id!: product,
      };
      final pending = _pending(account);
      final guest = _products(state['guest']);
      if (guest.isNotEmpty) {
        for (final product in guest) {
          final id = product.id!;
          if (!pending.containsKey(id)) {
            if (int.tryParse(id) != null) pending[id] = true;
            items[id] = product;
          }
        }
        // Chuyển dữ liệu khách và các mục chờ gửi trong cùng một lần lưu để
        // lần đăng nhập khác không lấy lại dữ liệu khi máy chủ chưa phản hồi.
        await _save(
          state,
          userId,
          items.values.toList(),
          pending,
          clearGuest: true,
        );
      }
      await _syncRemote(userId, pending);
    });
  }

  Future<void> addToWishlist(ProductModel product) =>
      _change(product.id ?? '', product);

  Future<void> removeFromWishlist(String productId) => _change(productId, null);

  bool isInWishlist(String productId) => wishlist.any((p) => p.id == productId);

  Future<void> _change(String productId, ProductModel? product) {
    final userId = _client.auth.currentUser?.id;
    if (productId.isEmpty) return Future<void>.value();
    return _enqueue(userId, () async {
      final state = _readState();
      final account = _account(state, userId);
      final items = [
        for (final item in _products(account['items']))
          if (item.id != productId) item,
        if (product != null) product,
      ];
      final pending = {
        ..._pending(account),
        if (userId != null && int.tryParse(productId) != null)
          productId: product != null,
      };
      await _save(state, userId, items, pending);
      if (userId != null) await _syncRemote(userId, pending);
    });
  }

  Future<void> _enqueue(String? userId, Future<void> Function() action) {
    // Tuần tự hóa dữ liệu máy và máy chủ để thao tác xóa không bị ghi đè khi tải lại.
    _tail = _tail.then((_) async {
      if (!_isCurrent(userId)) return;
      try {
        await action();
      } catch (_) {
        // Giữ bản trên máy và các thao tác chờ gửi nếu mạng lỗi hoặc bảng chưa được triển khai.
      }
    });
    return _tail;
  }

  bool _isCurrent(String? userId) =>
      !isClosed && _userId == userId && _client.auth.currentUser?.id == userId;

  Future<void> _syncRemote(String userId, Map<String, bool> pending) async {
    for (final entry in pending.entries) {
      if (!_isCurrent(userId)) return;
      final productId = int.parse(entry.key);
      if (entry.value) {
        try {
          await _client
              .from('wishlists')
              .upsert(
                {'user_id': userId, 'product_id': productId},
                onConflict: 'user_id,product_id',
                ignoreDuplicates: true,
              );
        } on PostgrestException catch (error) {
          // Sản phẩm cũ đã bị xóa không được chặn các mục còn lại.
          if (error.code != '23503') rethrow;
        }
      } else {
        await _client
            .from('wishlists')
            .delete()
            .eq('user_id', userId)
            .eq('product_id', productId);
      }
      final state = _readState();
      final account = _account(state, userId);
      final remaining = _pending(account)..remove(entry.key);
      await _save(state, userId, _products(account['items']), remaining);
    }
    if (!_isCurrent(userId)) return;
    final rows = await _client
        .from('wishlists')
        .select('products(*,product_variations(*),brands(*))')
        .eq('user_id', userId)
        .order('created_at')
        .order('product_id')
        .timeout(_networkTimeout);
    if (!_isCurrent(userId)) return;
    final state = _readState();
    final items = [
      for (final row in rows)
        if (row['products'] case final Map<String, dynamic> product)
          ProductModel.fromJson(product),
      // Giữ mục cũ chưa có mã sản phẩm tương ứng trên Supabase.
      for (final product in _products(_account(state, userId)['items']))
        if (int.tryParse(product.id!) == null) product,
    ];
    await _save(state, userId, items, const {});
  }

  Map _readState() {
    final data = _storage.read(_storageKey);
    if (data is List) return {'guest': data};
    return data is Map ? data : {};
  }

  Map _account(Map state, String? userId) {
    if (userId == null) return {'items': state['guest']};
    return (state['accounts'] as Map?)?[userId] as Map? ?? {};
  }

  Map<String, bool> _pending(Map account) =>
      Map<String, bool>.from(account['pending'] as Map? ?? {});

  List<ProductModel> _products(Object? data) => [
    if (data is List)
      for (final item in data.whereType<Map<String, dynamic>>())
        if (item['id']?.toString().isNotEmpty == true)
          ProductModel.fromJson(item),
  ];

  Future<void> _save(
    Map state,
    String? userId,
    List<ProductModel> items,
    Map<String, bool> pending, {
    bool clearGuest = false,
  }) async {
    final serialized = items.map((item) => item.toJson()).toList();
    await _storage.write(_storageKey, {
      ...state,
      if (userId == null) 'guest': serialized,
      if (clearGuest) 'guest': [],
      if (userId != null)
        'accounts': {
          ...?state['accounts'] as Map?,
          userId: {'items': serialized, 'pending': pending},
        },
    });
    if (_isCurrent(userId)) wishlist.value = items;
  }
}
