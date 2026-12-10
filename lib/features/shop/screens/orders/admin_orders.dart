import 'dart:async';

import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/common/widgets/app/app_section_heading.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/common/widgets/app/app_status_chip.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';
import 'package:online_shop/utils/theme/tokens/app_palette.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ordered_item_detail.dart/ordered_item_detail.dart';

Future<bool> canManageOrders(SupabaseClient client) async {
  final user = client.auth.currentUser;
  if (user == null) return false;
  final profile = await client.from('profiles').select('role').eq('id', user.id).maybeSingle();
  return client.auth.currentUser?.id == user.id && profile?['role'] == 'admin';
}

class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen> {
  static const _pageSize = 30;
  static const _transitions = <String, List<String>>{
    'pending_payment': ['cancelled'],
    'confirmed': ['packing', 'cancelled'],
    'packing': ['shipping', 'cancelled'],
    'shipping': ['delivered'],
    'delivered': ['completed'],
  };
  final _client = Supabase.instance.client;
  List<OrderModel> _orders = [];
  StreamSubscription<AuthState>? _auth;
  String? _userId;
  String _status = '';
  String? _error;
  bool _authorized = false;
  bool _loading = false;
  bool _more = false;
  bool _updating = false;

  @override
  void initState() {
    super.initState();
    _userId = _client.auth.currentUser?.id;
    _auth = _client.auth.onAuthStateChange.listen((event) {
      final userId = _client.auth.currentUser?.id;
      if (!mounted || userId == _userId) return;
      setState(() {
        _userId = userId;
        _authorized = false;
        _orders = [];
      });
      if (!_loading) unawaited(_load());
    });
    _load();
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final account = _client.auth.currentUser?.id;
    try {
      final allowed = await canManageOrders(_client);
      if (!mounted) return;
      if (!allowed) {
        setState(() {
          _authorized = false;
          _orders = [];
          _error = 'Chỉ quản trị viên được quản lý đơn hàng.';
        });
        return;
      }
      var query = _client.from('orders').select();
      if (_status.isNotEmpty) query = query.eq('status', _status);
      final offset = next ? _orders.length : 0;
      final rows = await query
          .order('requires_manual_review', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + _pageSize - 1);
      if (!mounted || account != _client.auth.currentUser?.id) return;
      setState(() {
        _authorized = true;
        _orders = [if (next) ..._orders, ...rows.map(OrderModel.fromJson)];
        _more = rows.length == _pageSize;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          if (!next) {
            _authorized = false;
            _orders = [];
          }
          _error = 'Không thể tải danh sách đơn hàng.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (account != _client.auth.currentUser?.id) unawaited(_load());
      }
    }
  }

  String _label(String status) => status == 'paid_out_of_stock'
      ? 'Đã thu tiền, thiếu hàng'
      : AppOrderStatus.fromCode(status)?.label ?? status;

  String _rpcError(String code) {
    if (code.startsWith('INVALID_TRANSITION_') || code == 'INVALID_STATE') {
      return 'Trạng thái đơn đã thay đổi. Vui lòng kiểm tra lại.';
    }
    return switch (code) {
      'FORBIDDEN_ADMIN_ONLY' => 'Chỉ quản trị viên được thay đổi đơn hàng.',
      'OUT_OF_STOCK' => 'Sản phẩm trong đơn không còn đủ tồn kho.',
      'ORDER_EXPIRED' => 'Đơn hàng đã hết hạn xác nhận.',
      'ORDER_NOT_FOUND' => 'Không tìm thấy đơn hàng.',
      'COUPON_INVALID' => 'Mã giảm giá của đơn không còn hợp lệ.',
      _ => 'Không thể cập nhật đơn hàng.',
    };
  }

  Future<void> _advance(OrderModel order, String status) async {
    String? note;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Chuyển sang ${_label(status).toLowerCase()}?'),
        content: TextField(
          decoration: const InputDecoration(labelText: 'Ghi chú'),
          onChanged: (value) => note = value.trim(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Đóng')),
          AppButton(label: 'Xác nhận', onPressed: () => Navigator.of(context).pop(true)),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _update(() => _client.rpc('advance_order_status', params: {
      'p_order_id': order.id!,
      'p_to': status,
      if (note?.isNotEmpty == true) 'p_note': note,
    }));
  }

  Future<void> _update(Future<dynamic> Function() request, {bool resolveStock = false}) async {
    if (_updating || _loading || !_authorized) return;
    setState(() => _updating = true);
    String? message;
    try {
      if (!await canManageOrders(_client)) {
        message = _rpcError('FORBIDDEN_ADMIN_ONLY');
      } else {
        final result = await request();
        if (resolveStock) {
          message = switch (result) {
            'out_of_stock' => 'Kho vẫn thiếu hàng. Đơn đang chờ xử lý.',
            'refund_pending' => 'Đã đánh dấu chờ hoàn tiền.',
            'ok' => 'Đã cấp hàng và xác nhận đơn.',
            _ => 'Phản hồi xử lý đơn không hợp lệ.',
          };
        }
      }
    } on PostgrestException catch (error) {
      message = _rpcError(error.message);
    } catch (_) {
      message = 'Không thể cập nhật đơn hàng.';
    } finally {
      if (mounted) {
        if (message != null) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        }
        await _load();
        if (mounted) setState(() => _updating = false);
      }
    }
  }

  Future<void> _resolveOutOfStock(OrderModel order, String action) async {
    if (action == 'request_refund') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Đánh dấu đơn chờ hoàn tiền?'),
          content: const Text('Đơn sẽ được hủy và chuyển sang đối soát hoàn tiền.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Giữ đơn')),
            TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Xác nhận')),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    await _update(() => _client.rpc('resolve_paid_out_of_stock', params: {
      'p_order_id': order.id!, 'p_action': action,
    }), resolveStock: true);
  }

  bool _canConfirmCod(OrderModel order) => order.id != null &&
      order.paymentMethod == 'cod' && order.orderStatus == 'pending_payment' &&
      order.expiresAt?.isAfter(DateTime.now()) == true;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Quản trị')),
    body: RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(AppInsets.of(context).lg),
        children: [
          const AppSectionHeading(title: 'Quản trị đơn hàng'),
          SizedBox(height: AppInsets.of(context).md),
          if (_loading) const LinearProgressIndicator(),
          if (_error case final error?)
            ListTile(title: Text(error), onTap: () => _load()),
          if (_authorized) ...[
            DropdownButtonFormField<String>(
              value: _status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Lọc trạng thái'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Tất cả')),
                for (final status in AppOrderStatus.values.map((value) => value.code))
                  DropdownMenuItem(value: status, child: Text(_label(status))),
              ],
              onChanged: _loading || _updating ? null : (value) {
                if (value == null) return;
                setState(() {
                  _status = value;
                  _orders = [];
                  _more = false;
                });
                _load();
              },
            ),
            if (!_loading && _orders.isEmpty) const ListTile(title: Text('Không có đơn trong bộ lọc này.')),
            SizedBox(height: AppInsets.of(context).md),
            for (final order in _orders) _orderCard(order),
            if (_more)
              AppButton(label: 'Xem thêm', onPressed: _loading || _updating ? null : () => _load(next: true)),
          ],
        ],
      ),
    ),
  );

  Widget _orderCard(OrderModel order) {
    final status = AppOrderStatus.fromCode(order.orderStatus ?? '');
    final insets = AppInsets.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: insets.md),
      child: AppPanel(
        color: order.requiresManualReview ? Theme.of(context).colorScheme.errorContainer : null,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(order.orderID ?? ''),
            subtitle: Text(order.paymentMethod == 'cod' ? 'COD' : 'VNPay'),
            trailing: AppPriceText(order.totalPrice ?? 0),
            onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
              builder: (_) => OrderItemDetailScreen(orderModel: order),
            )),
          ),
          if (status != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppStatusChip(status: status, paymentMethod: order.paymentMethod),
            )
          else
            Text(_label(order.orderStatus ?? '')),
          if (order.requiresManualReview)
            Text(order.manualReviewReason ?? 'Đơn cần nhân viên xác nhận'),
          if (order.id != null)
            Wrap(
              spacing: insets.sm,
              runSpacing: insets.xs,
              children: [
                if (order.orderStatus == 'paid_out_of_stock' && order.paymentStatus == 'paid') ...[
                  AppButton(label: 'Thử cấp lại hàng',
                    onPressed: _loading || _updating ? null : () => _resolveOutOfStock(order, 'retry_stock')),
                  AppButton(label: 'Đánh dấu chờ hoàn tiền', variant: AppButtonVariant.secondary,
                    onPressed: _loading || _updating ? null : () => _resolveOutOfStock(order, 'request_refund')),
                ],
                if (_canConfirmCod(order))
                  AppButton(
                    label: 'Xác nhận đơn COD',
                    onPressed: _loading || _updating ? null : () => _update(() => _client.rpc('confirm_cod_order', params: {'p_order_id': order.id!})),
                  ),
                for (final next in _transitions[order.orderStatus] ?? const <String>[])
                  AppButton(
                    label: next == 'cancelled' ? 'Hủy đơn' : _label(next),
                    variant: AppButtonVariant.secondary,
                    onPressed: _loading || _updating ? null : () => _advance(order, next),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
