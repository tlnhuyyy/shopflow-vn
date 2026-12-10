import 'dart:async';

import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/common/widgets/app/app_status_chip.dart';
import 'package:online_shop/common/widgets/app/app_transitions.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_palette.dart';
import 'package:online_shop/utils/theme/tokens/app_times.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/utils/http/payments/payment_expiry_countdown.dart';
import 'package:online_shop/utils/http/payments/payment_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../orders/order.dart';

class OrderSuccessfulScreen extends StatefulWidget {
  const OrderSuccessfulScreen({super.key, required this.result, required this.gateway});

  final PaymentStartResult result;
  final PaymentGateway gateway;

  @override
  State<OrderSuccessfulScreen> createState() => _OrderSuccessfulScreenState();
}

class _OrderSuccessfulScreenState extends State<OrderSuccessfulScreen> {
  final _client = Supabase.instance.client;
  RealtimeChannel? _channel;
  final _subscriptionReady = Completer<void>();
  Timer? _timeout;
  Timer? _poll;
  Map<String, dynamic>? _order;
  bool _opening = false;
  bool _browserClosed = false;
  bool _timedOut = false;
  bool _reading = false;
  bool _attemptFailed = false;
  bool _readAgain = false;
  String? _error;
  String? _paymentError;

  bool get _manual => _order?['requires_manual_review'] == true;
  bool get _cancelled => _order?['status'] == 'cancelled';
  bool get _paid => _order?['payment_status'] == 'paid';
  bool get _failed => _order?['payment_status'] == 'failed' || _attemptFailed;
  bool get _cod => widget.gateway is CodGateway;
  DateTime? get _expiresAt => DateTime.tryParse(_order?['expires_at']?.toString() ?? '');
  bool get _awaitingPayment => !_cod && !_paid && _order?['status'] == 'pending_payment';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_cod) {
        unawaited(_readOrder());
      } else {
        unawaited(_openPayment());
      }
    });
  }

  void _subscribeToOrder() {
    // Cập nhật trạng thái qua Supabase Realtime trên bảng `orders`.
    _channel ??= _client.channel('checkout:${widget.result.orderId}:${identityHashCode(this)}')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'orders',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq,
                column: 'id', value: widget.result.orderId),
            callback: (_) {
              if (!_opening) unawaited(_readOrder());
            },
          ).subscribe((status, error) {
            if (status == RealtimeSubscribeStatus.subscribed && !_subscriptionReady.isCompleted) {
              _subscriptionReady.complete();
            }
          });
  }

  Future<void> _openPayment({bool retry = false}) async {
    if (_opening || (retry && !_canRetry)) return;
    setState(() {
      _opening = true;
      _error = null;
      _paymentError = null;
    });
    try {
      final result = retry
          ? await const VnpayGateway().retryPayment(widget.result.orderId)
          : widget.result;
      if (!mounted) return;
      _timeout?.cancel();
      _poll?.cancel();
      setState(() {
        _timedOut = false;
        _attemptFailed = false;
      });
      _subscribeToOrder();
      await _subscriptionReady.future.timeout(const Duration(seconds: 5), onTimeout: () {});
      if (!mounted) return;
      _browserClosed = !await widget.gateway.openOnline(context, result);
    } catch (error) {
      _browserClosed = true;
      if (!mounted) return;
      setState(() {
        _opening = false;
        _paymentError = error is CheckoutException ? error.message : 'Không thể mở VNPay.';
      });
      await _readOrder();
      return;
    }
    if (!mounted) return;
    setState(() => _opening = false);
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_readOrder()));
    _timeout = Timer(const Duration(minutes: 5), () {
      _poll?.cancel();
      if (mounted) setState(() => _timedOut = true);
    });
    await _readOrder();
  }

  Future<void> _readOrder() async {
    if (!mounted) return;
    if (_reading) {
      _readAgain = true;
      return;
    }
    setState(() => _reading = true);
    try {
      final response = await _client.from('orders')
          .select('status,payment_status,requires_manual_review,expires_at')
          .eq('id', widget.result.orderId).single();
      // Lần thanh toán VNPay bị từ chối lưu trong `payments`. Đơn có thể vẫn ở trạng thái chưa thanh toán.
      final attempt = !_cod && response['status'] == 'pending_payment'
          ? await _client.from('payments').select('status')
              .eq('order_id', widget.result.orderId).order('id', ascending: false)
              .limit(1).maybeSingle()
          : null;
      if (!mounted) return;
      setState(() {
        _order = response;
        _attemptFailed = attempt?['status'] == 'failed';
        _error = null;
      });
      if (_paid || _cancelled || _manual) {
        _poll?.cancel();
        _timeout?.cancel();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể kiểm tra trạng thái đơn hàng.');
    } finally {
      if (mounted) {
        setState(() => _reading = false);
        if (_readAgain) {
          _readAgain = false;
          unawaited(_readOrder());
        }
      }
    }
  }

  bool get _canRetry => canRetryVnpay(awaitingPayment: _awaitingPayment && !_manual, expiresAt: _expiresAt) &&
      (_failed || _browserClosed || _timedOut);

  @override
  void dispose() {
    _poll?.cancel();
    _timeout?.cancel();
    final channel = _channel;
    if (channel != null) _client.removeChannel(channel);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = _manual ? 'Đơn cần nhân viên xác nhận'
        : _cancelled ? 'Đơn hàng đã bị hủy'
        : _paid ? 'Đặt hàng thành công'
        : _cod ? 'Đã đặt đơn COD'
        : _failed ? 'Thanh toán chưa thành công'
        : _timedOut ? 'Chưa nhận được xác nhận thanh toán'
        : 'Đang xác nhận thanh toán';

    final insets = AppInsets.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final status = AppOrderStatus.fromCode(_order?['status']?.toString() ?? '');
    final needsAttention = _manual || _cancelled || _failed || _timedOut;

    return Scaffold(
      appBar: AppBar(title: Text(_cod ? 'Đặt hàng' : 'Thanh toán VNPay')),
      body: ListView(
        padding: EdgeInsets.all(insets.lg),
        children: [
          AppPanel(
            color: needsAttention ? colors.errorContainer : colors.primaryContainer,
            children: [
              if (status != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppStatusChip(status: status, paymentMethod: _cod ? 'cod' : 'vnpay'),
                ),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    color: needsAttention ? colors.onErrorContainer : colors.onPrimaryContainer,
                  ),
                ),
              ),
              Text('Mã đơn ${widget.result.orderCode}'),
              AppPriceText(widget.result.totalVnd, role: AppPriceRole.total),
              if (_cod && !_manual && !_cancelled && !_paid)
                const Text('Bạn thanh toán khi nhận hàng.'),
              if (_awaitingPayment)
                if (_expiresAt case final expiresAt?)
                  PaymentExpiryCountdown(
                    expiresAt: expiresAt,
                    onExpired: () => setState(() {}),
                  ),
              if (_error case final message?) Text(message),
              if (_paymentError case final message?) Text(message),
            ],
          ),
          SizedBox(height: insets.md),
          AppTransitions.rise(
            context,
            delay: AppTimes.fast,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: insets.sm,
              children: [
                if (_canRetry)
                  AppButton(
                    label: 'Thanh toán lại',
                    loading: _opening,
                    onPressed: _reading || _opening ? null : () => _openPayment(retry: true),
                  ),
                AppButton(
                  label: 'Kiểm tra lại',
                  loading: _reading,
                  onPressed: _opening ? null : () async {
                    setState(() => _paymentError = null);
                    await _readOrder();
                  },
                  variant: AppButtonVariant.secondary,
                ),
                AppButton(
                  label: 'Xem đơn hàng',
                  onPressed: _opening ? null : () => Get.off(() => const OrderScreen()),
                  variant: AppButtonVariant.text,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
