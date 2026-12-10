import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../formatters/vnd.dart';

class PaymentStartResult {
  const PaymentStartResult(
    this.orderId,
    this.orderCode,
    this.totalVnd,
    this.paymentUrl,
  );

  final int orderId;
  final String orderCode;
  final int totalVnd;
  final Uri? paymentUrl;
}

class CheckoutException implements Exception {
  const CheckoutException(this.code, {this.orderCode});

  final String code;
  final String? orderCode;

  String get message => switch (code) {
    'CART_ITEMS_UNAVAILABLE' =>
      'Giỏ hàng có sản phẩm đã ngừng bán. Hãy bỏ sản phẩm đó và xác nhận lại.',
    'CART_STOCK_UNAVAILABLE' =>
      'Số lượng trong giỏ vượt tồn kho. Hãy cập nhật giỏ trước khi đặt hàng.',
    'CART_EMPTY' => 'Chưa chọn sản phẩm nào trong giỏ để thanh toán.',
    'ADDRESS_NOT_FOUND' => 'Không tìm thấy địa chỉ giao hàng.',
    'COUPON_SAME_TYPE' =>
      'Mỗi đơn dùng tối đa 1 mã freeship và 1 mã giảm giá sản phẩm. Hai mã bạn nhập cùng một loại.',
    'COUPON_INVALID' =>
      'Không áp được mã giảm giá. Mã có thể đã hết hạn, hết lượt, chưa đủ giá trị đơn tối thiểu, hoặc bạn còn một đơn chờ thanh toán đang giữ mã (đơn VNPay tự nhả mã sau 30 phút; huỷ đơn đó để dùng ngay).',
    'SHIPPING_FEE_UNAVAILABLE' => 'Chưa hỗ trợ giao tới tỉnh/thành này',
    'SHIPPING_ADDRESS_INVALID' => 'Địa chỉ giao hàng không khớp khu vực.',
    'VARIATION_REQUIRED' => 'Vui lòng chọn biến thể cho sản phẩm trong giỏ.',
    'ORDER_ALREADY_PAID' => 'Đơn này đã được thanh toán.',
    'VNPAY_ZERO_AMOUNT' => 'Đơn có tổng bằng 0 đồng. Vui lòng chọn COD.',
    'VNPAY_AMOUNT_OUT_OF_RANGE' =>
      'Tổng tiền nằm ngoài giới hạn thanh toán VNPay.',
    'ORDER_NOT_FOUND' => 'Không tìm thấy đơn hàng.',
    'ORDER_ACCESS_DENIED' => 'Không thể truy cập đơn hàng này.',
    'ORDER_CANCELLED' => 'Đơn đã hủy, vui lòng đặt lại.',
    'PAYMENT_WINDOW_CLOSED' => 'Đơn đã hết hạn thanh toán.',
    // Chặn thanh toán lại khi lần trước chưa có kết quả để tránh trừ tiền hai lần.
    'PAYMENT_UNDER_RECONCILIATION' =>
      'Lần thanh toán trước chưa rõ kết quả nên chúng tôi đang đối soát với VNPay. '
          'Vui lòng KHÔNG thanh toán lại; hãy xem mục Đơn hàng sau ít phút.',
    'NOT_A_VNPAY_ORDER' => 'Đơn hàng không dùng phương thức VNPay.',
    'ORDER_TOTAL_TOO_LARGE' => 'Tổng tiền đơn hàng vượt giới hạn.',
    'UNAUTHENTICATED' => 'Vui lòng đăng nhập lại để tiếp tục.',
    'AUTH_UNAVAILABLE' => 'Hiện chưa thể xác thực tài khoản.',
    'CLIENT_IP_UNAVAILABLE' => 'VNPay chưa thể nhận diện kết nối hiện tại.',
    'INVALID_REQUEST' => 'Thông tin gửi đi không hợp lệ.',
    'METHOD_NOT_ALLOWED' => 'Yêu cầu thanh toán không được hỗ trợ.',
    'VNPAY_PLATFORM_UNSUPPORTED' =>
      'Vui lòng dùng ứng dụng Android hoặc iOS để thanh toán VNPay.',
    _ => 'Chưa thể xử lý thanh toán. Vui lòng kiểm tra mục Đơn hàng.',
  };
}

abstract class PaymentGateway {
  const PaymentGateway(this.method);

  final String method;

  Future<PaymentStartResult> start(
    int addressId, {
    String? couponCode,
    String? shipCouponCode,
    String? note,
  }) => _invokePayment('create-payment', {
    'address_id': addressId,
    'method': method,
    if (couponCode != null) 'coupon_code': couponCode,
    if (shipCouponCode != null) 'ship_coupon_code': shipCouponCode,
    if (note != null) 'note': note,
  });

  Future<PaymentStartResult> _invokePayment(
    String function,
    Map<String, Object> body,
  ) async {
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) {
      throw const CheckoutException('UNAUTHENTICATED');
    }
    try {
      final response = await client.functions.invoke(function, body: body);
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['error'] is String) {
        throw CheckoutException(
          data['error'] as String,
          orderCode: data['order_code'] as String?,
        );
      }
      return PaymentStartResult(
        data['order_id'] as int,
        data['order_code'] as String,
        readVnd(data['total_vnd'])!,
        data['payment_url'] is String
            ? Uri.tryParse(data['payment_url'] as String)
            : null,
      );
    } on FunctionException catch (error) {
      final details = error.details;
      throw CheckoutException(switch (error.status) {
        401 => 'UNAUTHENTICATED',
        403 => 'ORDER_ACCESS_DENIED',
        _ =>
          details is Map
              ? details['error']?.toString() ?? 'CHECKOUT_UNAVAILABLE'
              : 'CHECKOUT_UNAVAILABLE',
      }, orderCode: details is Map ? details['order_code']?.toString() : null);
    }
  }

  Future<bool> openOnline(BuildContext context, PaymentStartResult result);
}

class CodGateway extends PaymentGateway {
  const CodGateway() : super('cod');

  @override
  Future<bool> openOnline(
    BuildContext context,
    PaymentStartResult result,
  ) async => false;
}

class VnpayGateway extends PaymentGateway {
  const VnpayGateway() : super('vnpay');

  static const minimumVnd = 5000;
  static const maximumVnd = 9999999999;
  static bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<PaymentStartResult> retryPayment(int orderId) async {
    if (!isSupportedPlatform)
      throw const CheckoutException('VNPAY_PLATFORM_UNSUPPORTED');
    return _invokePayment('retry-payment', {'order_id': orderId});
  }

  @override
  Future<bool> openOnline(
    BuildContext context,
    PaymentStartResult result,
  ) async {
    final url = result.paymentUrl;
    // Edge Function ký và đưa `vnp_ReturnUrl` vào đường dẫn thanh toán.
    final returnUrl = Uri.tryParse(url?.queryParameters['vnp_ReturnUrl'] ?? '');
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        returnUrl == null ||
        returnUrl.scheme != 'https' ||
        returnUrl.host.isEmpty) {
      throw CheckoutException(
        'CHECKOUT_UNAVAILABLE',
        orderCode: result.orderCode,
      );
    }
    final returned = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => _VnpayWebView(url, returnUrl)),
    );
    return returned ?? false;
  }
}

class _VnpayWebView extends StatefulWidget {
  const _VnpayWebView(this.url, this.returnUrl);

  final Uri url;
  final Uri returnUrl;

  @override
  State<_VnpayWebView> createState() => _VnpayWebViewState();
}

class _VnpayWebViewState extends State<_VnpayWebView> {
  WebViewController? _controller;
  bool _returning = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
              return NavigationDecision.prevent;
            }
            if (uri.origin == widget.returnUrl.origin &&
                uri.path == widget.returnUrl.path) {
              if (request.isMainFrame && mounted && !_returning) {
                _returning = true;
                Navigator.of(context).pop(true);
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _loadFailed = true);
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => _controller = controller);
      await controller.loadRequest(widget.url);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Thanh toán VNPay')),
    body:
        _loadFailed
            ? const Center(
              child: Text('Không thể mở VNPay. Hãy quay lại để kiểm tra đơn.'),
            )
            : _controller == null
            ? const Center(child: CircularProgressIndicator())
            : WebViewWidget(controller: _controller!),
  );
}
