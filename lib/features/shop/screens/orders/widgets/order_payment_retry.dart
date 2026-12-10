import 'package:flutter/material.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';
import 'package:online_shop/utils/http/payments/payment_expiry_countdown.dart';
import 'package:online_shop/utils/http/payments/payment_gateway.dart';

import '../../order_successful_screen/order_successful.dart';

class OrderPaymentRetry extends StatefulWidget {
  const OrderPaymentRetry({super.key, required this.order, required this.onRefresh});

  final OrderModel order;
  final Future<void> Function() onRefresh;

  static bool isEligible(OrderModel order) => canRetryVnpay(
    awaitingPayment: order.id != null && order.paymentMethod == 'vnpay' &&
        order.orderStatus == 'pending_payment' && order.paymentStatus != 'paid' && !order.requiresManualReview,
    expiresAt: order.expiresAt,
  );

  @override
  State<OrderPaymentRetry> createState() => _OrderPaymentRetryState();
}

class _OrderPaymentRetryState extends State<OrderPaymentRetry> {
  bool _starting = false;

  Future<void> _retry() async {
    if (_starting || !OrderPaymentRetry.isEligible(widget.order)) return;
    final orderId = widget.order.id!;
    final refresh = widget.onRefresh;
    const gateway = VnpayGateway();
    setState(() => _starting = true);
    try {
      final result = await gateway.retryPayment(orderId);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => OrderSuccessfulScreen(result: result, gateway: gateway),
      ));
      if (mounted) await refresh();
    } catch (error) {
      if (!mounted) return;
      final failure = error is CheckoutException ? error : const CheckoutException('CHECKOUT_UNAVAILABLE');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure.message)));
      if (const {'ORDER_ALREADY_PAID', 'ORDER_CANCELLED', 'ORDER_ACCESS_DENIED', 'PAYMENT_WINDOW_CLOSED'}
          .contains(failure.code)) {
        await refresh();
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.order.expiresAt case final expiresAt?) PaymentExpiryCountdown(expiresAt: expiresAt, onExpired: () => setState(() {})),
      if (OrderPaymentRetry.isEligible(widget.order)) TextButton(
        onPressed: _starting ? null : _retry,
        child: Text(_starting ? 'Đang mở VNPay…' : 'Thanh toán lại'),
      ),
    ],
  );
}
