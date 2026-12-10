import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cart_item_model.dart';

class CartController extends GetxController {
  final cartItems = <CartItem>[].obs;
  final legacyItemsPending = false.obs;
  final loadError = RxnString();
  final _client = Supabase.instance.client;
  Future<void> _tail = Future<void>.value();
  StreamSubscription<AuthState>? _auth;
  String? _userId;

  /// Chỉ tính tiền các món đã chọn. `prepare_checkout` cũng lọc theo `selected`.
  List<CartItem> get selectedItems =>
      cartItems.where((item) => item.selected && item.purchasable).toList();
  bool get allSelected {
    final candidates = cartItems.where((item) => item.purchasable);
    return candidates.isNotEmpty && candidates.every((item) => item.selected);
  }

  int get selectedQuantity =>
      selectedItems.fold(0, (sum, item) => sum + item.quantity);
  int get subTotal =>
      selectedItems.fold(0, (sum, item) => sum + item.price * item.quantity);
  int get savings => selectedItems.fold(0, (sum, item) {
    final original = item.originalPrice;
    return original != null && original > item.price
        ? sum + (original - item.price) * item.quantity
        : sum;
  });
  int get totalPrice => subTotal;

  @override
  void onInit() {
    super.onInit();
    _auth = _client.auth.onAuthStateChange.listen((_) => _syncAccount());
    _syncAccount();
  }

  void _syncAccount() {
    final userId = _client.auth.currentUser?.id;
    if (_userId == userId) return;
    _userId = userId;
    cartItems.clear();
    legacyItemsPending.value = false;
    loadError.value = null;
    unawaited(refresh());
  }

  @override
  void onClose() {
    _auth?.cancel();
    super.onClose();
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final task = _tail.then((_) => action());
    _tail = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return task;
  }

  Future<void> refresh() => _enqueue(() async {
    final user = _client.auth.currentUser?.id;
    if (user == null) return;
    try {
      await _migrate(user);
      await _load(user);
      if (_userId == user) loadError.value = null;
    } catch (_) {
      if (_userId == user)
        loadError.value = 'Không thể tải giỏ hàng. Vui lòng thử lại.';
    }
  });

  Future<void> _load(String user) async {
    // PostgREST phân biệt quan hệ sản phẩm và biến thể qua các khóa ngoại.
    final rows = await _client
        .from('cart_items')
        .select(
          'id,product_id,variation_id,quantity,selected,products!cart_items_product_id_fkey(title,thumbnail_url,price_vnd,sale_price_vnd,is_active,stock),'
          'product_variations!fk_cart_variation(attributes,price_vnd,stock)',
        )
        .eq('user_id', user)
        .order('id');
    if (_userId != user) return;
    final loaded =
        rows.map((row) {
          final product = row['products'] as Map?;
          final variation = row['product_variations'] as Map?;
          // Tách phép đọc `?[]` khỏi toán tử ba ngôi để Dart phân tích đúng.
          final active = product?['is_active'] == true;
          final productPrice = product?['price_vnd'];
          final productStock = product?['stock'];
          final variationStock = variation?['stock'];
          final rawTitle = product?['title'];
          final rawPrice =
              variation?['price_vnd'] ??
              product?['sale_price_vnd'] ??
              product?['price_vnd'];
          return CartItem.fromJson({
            'rowId': row['id'],
            'id': row['product_id'],
            'title': active ? rawTitle : 'Sản phẩm không còn bán',
            'image': product?['thumbnail_url'] ?? '',
            'quantity': row['quantity'],
            'price': rawPrice,
            'variationID': row['variation_id'],
            'variationAttributes': variation?['attributes'],
            'selected': row['selected'],
            // Biến thể không có giá khuyến mãi riêng; giá gốc chỉ có ở sản phẩm đơn.
            'originalPrice': variation == null ? productPrice : null,
            'stock': variation == null ? productStock : variationStock,
            'available': active,
          });
        }).toList();

    final staleIds =
        loaded
            .where((item) => !item.purchasable && item.selected)
            .map((item) => item.rowId)
            .whereType<int>()
            .toList();
    if (staleIds.isNotEmpty) {
      cartItems.assignAll([
        for (final item in loaded)
          !item.purchasable && item.selected
              ? item.copyWith(selected: false)
              : item,
      ]);
      try {
        await _client
            .from('cart_items')
            .update({'selected': false})
            .eq('user_id', user)
            .inFilter('id', staleIds);
      } catch (_) {}
    } else {
      cartItems.assignAll(loaded);
    }
  }

  Future<bool> addToCart(CartItem item) {
    final user = _client.auth.currentUser?.id;
    return _enqueue(() async {
      try {
        if (user == null || _client.auth.currentUser?.id != user) {
          Get.snackbar('Giỏ hàng', 'Vui lòng đăng nhập để thêm vào giỏ.');
          return false;
        }
        await _migrate(user);
        final product = int.tryParse(item.id);
        if (product == null) throw const FormatException();
        final variation = await _resolveVariation(product, item);
        await _writeQuantity(user, product, variation, item.quantity);
      } catch (_) {
        Get.snackbar(
          'Giỏ hàng',
          'Không thể thêm sản phẩm. Hãy kiểm tra biến thể hoặc số lượng.',
        );
        return false;
      }
      try {
        await _load(user);
      } catch (_) {
        if (_userId == user)
          loadError.value = 'Không thể tải giỏ hàng. Vui lòng thử lại.';
      }
      return true;
    });
  }

  Future<int?> _resolveVariation(int product, CartItem item) async {
    final row =
        await _client
            .from('products')
            .select('requires_variation,is_active')
            .eq('id', product)
            .maybeSingle();
    if (row == null || row['is_active'] != true) throw const FormatException();
    if (item.variationAttributes.isEmpty &&
        item.variationID == null &&
        row['requires_variation'] != true) {
      return null;
    }
    if (item.variationAttributes.isEmpty &&
        row['requires_variation'] != true &&
        item.variationID == item.id)
      return null;
    final variants = await _client
        .from('product_variations')
        .select('id,attributes')
        .eq('product_id', product);
    final requested = int.tryParse(item.variationID ?? '');
    if (requested != null &&
        variants.any((variant) => variant['id'] == requested))
      return requested;
    final matches =
        variants.where((variant) {
          final attributes = (variant['attributes'] as Map).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          );
          return item.variationAttributes.isNotEmpty &&
              const DeepCollectionEquality().equals(
                attributes,
                item.variationAttributes,
              );
        }).toList();
    if (matches.length == 1) return matches.single['id'] as int;
    throw const FormatException();
  }

  Future<Map<String, dynamic>?> _line(
    String user,
    int product,
    int? variation,
  ) {
    final query = _client
        .from('cart_items')
        .select('id,quantity')
        .eq('user_id', user)
        .eq('product_id', product);
    return (variation == null
            ? query.isFilter('variation_id', null)
            : query.eq('variation_id', variation))
        .maybeSingle();
  }

  Future<void> _writeQuantity(
    String user,
    int product,
    int? variation,
    int quantity, {
    bool minimum = false,
  }) async {
    for (var attempt = 0; attempt < 4; attempt++) {
      if (_client.auth.currentUser?.id != user)
        throw StateError('Account changed');
      final line = await _line(user, product, variation);
      final previous = line?['quantity'] as int? ?? 0;
      final next =
          minimum
              ? (previous > quantity ? previous : quantity)
              : previous + quantity;
      if (next < 1 || next > 999) throw const FormatException();
      if (previous == next) return;
      if (line == null) {
        try {
          await _client.from('cart_items').insert({
            'user_id': user,
            'product_id': product,
            'variation_id': variation,
            'quantity': next,
          });
          return;
        } on PostgrestException catch (error) {
          if (error.code != '23505') rethrow;
        }
      } else {
        final updated = await _client
            .from('cart_items')
            .update({'quantity': next})
            .eq('user_id', user)
            .eq('id', line['id'] as int)
            .eq('quantity', previous)
            .select('id');
        if (updated.isNotEmpty) return;
      }
    }
    throw StateError('Cart updated concurrently');
  }

  /// Cập nhật ô chọn ngay và khôi phục nếu lưu thất bại.
  Future<void> setSelected(CartItem item, bool selected) =>
      _setSelectedRows([item], selected);

  Future<void> setAllSelected(bool selected) => _setSelectedRows(
    cartItems
        .where(
          (item) =>
              selected
                  ? item.purchasable && !item.selected
                  : item.selected,
        )
        .toList(),
    selected,
  );

  Future<void> _setSelectedRows(List<CartItem> items, bool selected) {
    final user = _client.auth.currentUser?.id;
    final ids = items.map((item) => item.rowId).whereType<int>().toSet();
    if (user == null || ids.isEmpty) return Future<void>.value();
    _patch(ids, (item) => item.copyWith(selected: selected));
    return _enqueue(() async {
      try {
        await _client
            .from('cart_items')
            .update({'selected': selected})
            .eq('user_id', user)
            .inFilter('id', ids.toList());
      } catch (_) {
        if (_userId == user) {
          try {
            await _load(user);
          } catch (_) {
            _patch(ids, (item) => item.copyWith(selected: !selected));
          }
          Get.snackbar(
            'Giỏ hàng',
            'Không lưu được lựa chọn. Vui lòng thử lại.',
          );
        }
      }
    });
  }

  /// Giới hạn số lượng theo tồn kho và tối đa 999.
  Future<void> changeQuantity(CartItem item, int quantity) {
    final user = _client.auth.currentUser?.id;
    final rowId = item.rowId;
    final limit = (item.stock ?? 999).clamp(1, 999);
    if (quantity > limit) {
      Get.snackbar('Giỏ hàng', 'Chỉ còn $limit sản phẩm trong kho.');
      return Future<void>.value();
    }
    if (user == null || rowId == null || quantity < 1)
      return Future<void>.value();
    final previous = item.quantity;
    _patch({rowId}, (line) => line.copyWith(quantity: quantity));
    return _enqueue(() async {
      try {
        final updated = await _client
            .from('cart_items')
            .update({'quantity': quantity})
            .eq('user_id', user)
            .eq('id', rowId)
            .select('id');
        if (updated.isEmpty) throw StateError('Row gone');
      } catch (_) {
        if (_userId == user) {
          try {
            await _load(user);
          } catch (_) {
            _patch({rowId}, (line) => line.copyWith(quantity: previous));
          }
          Get.snackbar(
            'Giỏ hàng',
            'Không đổi được số lượng. Vui lòng thử lại.',
          );
        }
      }
    });
  }

  void _patch(Set<int> rowIds, CartItem Function(CartItem) change) {
    cartItems.assignAll([
      for (final item in cartItems)
        rowIds.contains(item.rowId) ? change(item) : item,
    ]);
  }

  Future<void> removeFromCart(String id, {int? rowId}) {
    final user = _client.auth.currentUser?.id;
    // Xóa dòng trên màn hình ngay khi vuốt. Tải lại giỏ nếu xóa lỗi.
    if (rowId != null) cartItems.removeWhere((item) => item.rowId == rowId);
    return _enqueue(() async {
      if (user == null || _client.auth.currentUser?.id != user) return;
      try {
        final query = _client.from('cart_items').delete().eq('user_id', user);
        if (rowId != null) {
          await query.eq('id', rowId);
        } else {
          await query.eq('product_id', int.parse(id));
        }
        await _load(user);
      } catch (_) {
        Get.snackbar('Giỏ hàng', 'Không thể xóa sản phẩm. Vui lòng thử lại.');
        try {
          await _load(user);
        } catch (_) {}
      }
    });
  }

  Future<void> _migrate(String user) async {
    final prefs = await SharedPreferences.getInstance();
    const ownerKey = 'legacy_cart_migration_owner';
    const journalKey = 'legacy_cart_migration_targets';
    const keys = ['cart_items', '_tempCart'];
    final source = <String, String>{
      for (final key in keys)
        if (prefs.getString(key) != null) key: prefs.getString(key)!,
    };
    if (source.isEmpty || (prefs.getString(ownerKey) ?? user) != user) {
      if (_userId == user) legacyItemsPending.value = false;
      return;
    }
    if (_userId == user) legacyItemsPending.value = true;
    if (!await prefs.setString(ownerKey, user))
      throw StateError('Unable to save migration owner');
    final rawJournal = prefs.getString(journalKey);
    final journal =
        rawJournal == null
            ? <String, int>{}
            : Map<String, int>.from(jsonDecode(rawJournal) as Map);
    var pending = false;
    for (final entry in source.entries) {
      try {
        final remaining = <dynamic>[];
        final items = jsonDecode(entry.value) as List;
        for (var index = 0; index < items.length; index++) {
          final itemJson = items[index];
          try {
            final key = jsonEncode([
              entry.key,
              itemJson,
              items
                  .take(index + 1)
                  .where(
                    (value) =>
                        const DeepCollectionEquality().equals(value, itemJson),
                  )
                  .length,
            ]);
            if (journal[key] == 0) continue;
            final item = CartItem.fromJson(
              Map<String, dynamic>.from(itemJson as Map),
            );
            if (item.quantity < 1) throw const FormatException();
            final product = int.parse(item.id);
            final variation = await _resolveVariation(product, item);
            if (!journal.containsKey(key)) {
              final line = await _line(user, product, variation);
              final target = (line?['quantity'] as int? ?? 0) + item.quantity;
              if (target < 1 || target > 999) throw const FormatException();
              final saved = {...journal, key: target};
              if (!await prefs.setString(journalKey, jsonEncode(saved))) {
                throw StateError('Unable to save migration progress');
              }
              journal[key] = target;
            }
            await _writeQuantity(
              user,
              product,
              variation,
              journal[key]!,
              minimum: true,
            );
            final completed = {...journal, key: 0};
            if (!await prefs.setString(journalKey, jsonEncode(completed))) {
              throw StateError('Unable to save completed migration');
            }
            journal[key] = 0;
          } catch (_) {
            remaining.add(itemJson);
          }
        }
        if (remaining.isEmpty) {
          if (!await prefs.remove(entry.key)) pending = true;
        } else {
          // Giữ dữ liệu gốc đến khi ánh xạ xong mọi món. Nhật ký giúp lần thử lại không chuyển trùng.
          pending = true;
        }
      } catch (_) {
        pending = true;
      }
    }
    if (!pending) {
      await prefs.remove(journalKey);
      await prefs.remove(ownerKey);
    }
    if (_userId == user) legacyItemsPending.value = pending;
  }
}
