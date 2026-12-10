import 'dart:async';

import 'package:intl/intl.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/common/widgets/app/app_status_chip.dart';
import 'package:online_shop/utils/formatters/vnd.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';
import 'package:online_shop/utils/theme/tokens/app_palette.dart';
import 'package:get/get.dart';
import 'package:online_shop/features/authentication/screens/product_review_screen/product_review_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/order_payment_retry.dart';

class OrderItemDetailScreen extends StatefulWidget {
  const OrderItemDetailScreen({super.key, required this.orderModel});

  final OrderModel orderModel;

  @override
  State<OrderItemDetailScreen> createState() => _OrderItemDetailScreenState();
}

class _OrderItemDetailScreenState extends State<OrderItemDetailScreen> {
  final _client = Supabase.instance.client;
  RealtimeChannel? _channel;
  Timer? _poll;
  late OrderModel _order;
  List<Map<String, dynamic>> _history = [];
  int _request = 0;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _order = widget.orderModel;
    final id = _order.id;
    if (id == null) return;

    // Theo dõi thay đổi của đơn và lịch sử qua Supabase Realtime.
    _channel =
        _client
            .channel('order-detail:$id:${identityHashCode(this)}')
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'orders',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id',
                value: id,
              ),
              callback: (_) => unawaited(_load()),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'order_status_history',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'order_id',
                value: id,
              ),
              callback: (_) => unawaited(_load()),
            )
            .subscribe();
    unawaited(_load());
    _poll = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_load()),
    );
  }

  Future<void> _load() async {
    final id = _order.id;
    if (id == null || !mounted) return;
    final request = ++_request;
    try {
      final row =
          await _client
              .from('orders')
              .select('*,order_items(*)')
              .eq('id', id)
              .single();
      final history = await _client
          .from('order_status_history')
          .select('to_status,note,created_at')
          .eq('order_id', id)
          .order('id');
      if (!mounted || request != _request) return;
      setState(() {
        _order = OrderModel.fromJson(row);
        _history = history;
        _error = false;
      });
    } catch (_) {
      if (mounted && request == _request) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    final channel = _channel;
    if (channel != null) _client.removeChannel(channel);
    super.dispose();
  }

  bool _dangHuy = false;

  /// Chỉ chủ đơn thấy các nút này dù trang cũng dùng cho quản trị viên.
  /// RPC `customer_cancel_order` kiểm tra lại quyền và trạng thái đơn.
  bool get _laChuDon =>
      _order.userID != null &&
      _order.userID == _client.auth.currentUser?.id;

  bool get _coTheHuy =>
      _laChuDon &&
      _order.id != null &&
      !_order.requiresManualReview &&
      _order.paymentStatus == 'unpaid' &&
      (_order.orderStatus == 'pending_payment' ||
          (_order.orderStatus == 'confirmed' && _order.paymentMethod == 'cod'));

  bool get _coTheDanhGia =>
      _laChuDon &&
      _order.products.isNotEmpty &&
      (_order.orderStatus == 'delivered' || _order.orderStatus == 'completed');

  Future<void> _huyDon() async {
    final id = _order.id;
    if (id == null) return;
    final dongY = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Huỷ đơn hàng?'),
        content: Text(
          'Đơn ${_order.orderID ?? ''} sẽ bị huỷ và không khôi phục được. '
          'Mã giảm giá (nếu có) được trả lại.'
          '${_order.paymentMethod == 'vnpay' ? '\n\nNếu bạn đã thanh toán trên VNPay nhưng app chưa cập nhật, '
              'đừng huỷ — chờ vài phút. Khoản tiền về sau khi đơn đã huỷ sẽ được cửa hàng hoàn lại.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ đơn'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Huỷ đơn'),
          ),
        ],
      ),
    );
    if (dongY != true || !mounted) return;
    setState(() => _dangHuy = true);
    try {
      await _client.rpc(
        'customer_cancel_order',
        params: {'p_order_id': id},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã huỷ đơn hàng.')),
      );
      await _load();
    } on PostgrestException catch (e) {
      if (!mounted) return;
      final thongBao = switch (e.message) {
        'CANCEL_NOT_ALLOWED' =>
          'Đơn đã thanh toán hoặc đang được xử lý, không tự huỷ được. Hãy liên hệ cửa hàng.',
        'ORDER_NOT_FOUND' => 'Không tìm thấy đơn hàng.',
        'PAYMENT_UNDER_REVIEW' =>
          'Thanh toán VNPay của đơn đang được đối soát, chưa huỷ được. Cửa hàng sẽ xử lý và liên hệ bạn.',
        _ => 'Không huỷ được đơn. Vui lòng thử lại.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(thongBao)));
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không huỷ được đơn. Kiểm tra mạng rồi thử lại.')),
      );
    } finally {
      if (mounted) setState(() => _dangHuy = false);
    }
  }

  Widget _status(String? code) {
    final status = AppOrderStatus.fromCode(code ?? '');
    return status == null
        ? Text(
          code == 'paid_out_of_stock'
              ? 'Đã thu tiền, thiếu hàng'
              : 'Đang cập nhật',
        )
        : Align(
          alignment: Alignment.centerLeft,
          child: AppStatusChip(
            status: status,
            paymentMethod: _order.paymentMethod,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết đơn hàng')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(insets.lg),
          children: [
            if (_error)
              const Text('Không thể cập nhật đơn. Kéo xuống để thử lại.'),
            AppPanel(
              color: theme.colorScheme.primaryContainer,
              title: 'Đơn ${_order.orderID ?? ''}',
              children: [
                _status(_order.orderStatus),
                if (_order.requiresManualReview) ...[
                  const Text('Đơn cần nhân viên xác nhận'),
                  if (_order.manualReviewReason case final reason?)
                    Text(reason),
                ],
                if (_laChuDon && OrderPaymentRetry.isEligible(_order))
                  OrderPaymentRetry(order: _order, onRefresh: _load),
                if (_coTheHuy)
                  OutlinedButton.icon(
                    onPressed: _dangHuy ? null : _huyDon,
                    icon: const Icon(Icons.cancel_outlined),
                    label: Text(_dangHuy ? 'Đang huỷ...' : 'Huỷ đơn'),
                  ),
                if (_coTheDanhGia)
                  FilledButton.icon(
                    onPressed: () => Get.to(
                      () => ProductReviewScreen(orderModel: _order),
                    ),
                    icon: const Icon(Icons.star_outline),
                    label: const Text('Đánh giá sản phẩm'),
                  ),
              ],
            ),
            if (_order.shippingAddress.isNotEmpty) ...[
              SizedBox(height: insets.md),
              AppPanel(
                title: 'Địa chỉ giao hàng',
                children: [
                  for (final address in _order.shippingAddress)
                    Text(
                      '${address.name} · ${address.phone}\n'
                      '${[address.street, address.wardName, address.city, address.state].where((part) => part != null && part.trim().isNotEmpty).join(', ')}',
                    ),
                ],
              ),
            ],
            SizedBox(height: insets.md),
            AppPanel(
              title: 'Sản phẩm',
              children: [
                for (final product in _order.products)
                  Row(
                    spacing: insets.sm,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              product['title']?.toString() ?? '',
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              [
                                product['variationLabel'],
                                'SL ${product['quantity']}',
                              ].whereType<String>().join(' · '),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: AppPriceText(
                          (readVnd(product['price']) ?? 0) *
                              (readVnd(product['quantity']) ?? 0),
                        ),
                      ),
                    ],
                  ),
                const Divider(),
                _amount(context, 'Tiền hàng', _order.subTotal ?? 0),
                _amount(context, 'Phí giao hàng', _order.shippingCost ?? 0),
                if (_order.discount > 0)
                  _amount(context, 'Giảm giá', -_order.discount),
                _amount(
                  context,
                  'Tổng đơn',
                  _order.totalPrice ?? 0,
                  role: AppPriceRole.total,
                ),
              ],
            ),
            SizedBox(height: insets.md),
            AppPanel(
              title: 'Lịch sử đơn hàng',
              children: [
                if (_history.isEmpty)
                  Text(
                    _error
                        ? 'Không thể tải lịch sử đơn hàng.'
                        : 'Chưa có cập nhật trạng thái.',
                    style: theme.textTheme.bodyMedium,
                  )
                else
                  Column(
                    children: [
                      for (var index = 0; index < _history.length; index++)
                        _historyEvent(
                          context,
                          _history[index],
                          index == _history.length - 1,
                        ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyEvent(
    BuildContext context,
    Map<String, dynamic> event,
    bool isLatest,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date =
        DateTime.tryParse(event['created_at']?.toString() ?? '')?.toLocal();
    final note = event['note']?.toString().trim() ?? '';
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: TSizes.lg,
            child: Column(
              children: [
                Container(
                  width: TSizes.md,
                  height: TSizes.md,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isLatest ? colors.primary : colors.surface,
                    border: Border.all(
                      color: colors.primary,
                      width: TSizes.dividerHeight * 2,
                    ),
                  ),
                ),
                if (!isLatest)
                  Expanded(
                    child: VerticalDivider(
                      width: TSizes.dividerHeight * 2,
                      thickness: TSizes.dividerHeight * 2,
                      color: colors.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: TSizes.sm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLatest ? 0 : TSizes.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isLatest) ...[
                    Text(
                      'Cập nhật mới nhất',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: TSizes.xs),
                  ],
                  _status(event['to_status'] as String?),
                  const SizedBox(height: TSizes.xs),
                  Text(
                    date == null
                        ? 'Chưa có thời gian cập nhật'
                        : DateFormat('HH:mm · dd/MM/yyyy').format(date),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: TSizes.sm),
                    Text(note, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amount(
    BuildContext context,
    String label,
    int value, {
    AppPriceRole role = AppPriceRole.regular,
  }) => Row(
    spacing: AppInsets.of(context).sm,
    children: [
      Expanded(child: Text(label)),
      Flexible(child: AppPriceText(value, role: role)),
    ],
  );
}
