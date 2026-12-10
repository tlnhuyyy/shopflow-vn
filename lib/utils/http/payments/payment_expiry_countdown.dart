import 'dart:async';

import 'package:flutter/material.dart';

bool canRetryVnpay({required bool awaitingPayment, required DateTime? expiresAt}) =>
    awaitingPayment && expiresAt?.isAfter(DateTime.now()) == true;

class PaymentExpiryCountdown extends StatefulWidget {
  const PaymentExpiryCountdown({super.key, required this.expiresAt, this.onExpired});

  final DateTime expiresAt;
  final VoidCallback? onExpired;

  @override
  State<PaymentExpiryCountdown> createState() => _PaymentExpiryCountdownState();
}

class _PaymentExpiryCountdownState extends State<PaymentExpiryCountdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant PaymentExpiryCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expiresAt != oldWidget.expiresAt) _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (!widget.expiresAt.isAfter(DateTime.now())) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (!widget.expiresAt.isAfter(DateTime.now())) {
        timer.cancel();
        widget.onExpired?.call();
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final milliseconds = widget.expiresAt.difference(DateTime.now()).inMilliseconds;
    if (milliseconds <= 0) return const Text('Đã hết hạn thanh toán.');
    final seconds = (milliseconds + 999) ~/ 1000;
    final clock = '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Text('Còn $clock trước khi đơn đến hạn tự hủy.');
  }
}
