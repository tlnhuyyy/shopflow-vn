import 'dart:async';

import 'package:flutter/material.dart';
import 'package:online_shop/common/widgets/app/app_panel.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:online_shop/features/personailization/screens/address/address.dart';
import 'package:online_shop/utils/formatters/vnd.dart';
import 'package:online_shop/utils/http/payments/payment_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../cart/controller/cart_controller.dart';
import '../cart/widgets/cart_item.dart';
import '../orders/order.dart';
import '../order_successful_screen/order_successful.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

/// Mã mẫu từ migration 0027 dùng được cho mọi giá trị đơn.
const _maGoiY = <(String, String, IconData)>[
  ('FREESHIP', 'Miễn phí ship', Icons.local_shipping_outlined),
  ('GIAM20K', 'Giảm 20.000 ₫', Icons.sell_outlined),
  ('CHAOBAN5', 'Giảm 5%, tối đa 50K', Icons.percent),
  ('MYKONOS15', 'Giảm 15%, tối đa 150K', Icons.card_giftcard),
];

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _client = Supabase.instance.client;
  final _cart = Get.find<CartController>();
  // Mỗi đơn nhận tối đa một mã giảm sản phẩm và một mã giảm phí vận chuyển.
  final _coupon = TextEditingController();
  final _shipCoupon = TextEditingController();
  final _note = TextEditingController();
  List<Map<String, dynamic>> _addresses = [];
  Map<String, dynamic>? _quote;
  int? _addressId;
  bool _vnpay = false;
  bool _loading = true;
  bool _quoting = false;
  bool _submitting = false;
  String? _errorCode;
  String? _error;
  String? _failedOrderCode;
  // Đợi khách ngừng gõ rồi cập nhật báo giá.
  Timer? _hoanBaoGia;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _hoanBaoGia?.cancel();
    _coupon.dispose();
    _shipCoupon.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  void _showFailure(Object error) {
    final failure = switch (error) {
      CheckoutException failure => failure,
      PostgrestException failure => CheckoutException(failure.message),
      _ => const CheckoutException('CHECKOUT_UNAVAILABLE'),
    };
    setState(() {
      _quote = null;
      _errorCode = failure.code;
      _failedOrderCode = failure.orderCode;
      _error =
          failure.orderCode == null
              ? failure.message
              : failure.message + ' Mã đơn ' + failure.orderCode! + '.';
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _quote = null;
      _error = null;
      _errorCode = null;
      _failedOrderCode = null;
    });
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw const CheckoutException('UNAUTHENTICATED');
      await _cart.refresh();
      final addresses = await _client
          .from('addresses')
          .select('id,receiver_name,street,province_name')
          .eq('user_id', user.id)
          .order('is_default', ascending: false)
          .order('id');
      if (!mounted) return;
      setState(() {
        _addresses = addresses;
        _addressId = addresses.isEmpty ? null : addresses.first['id'] as int;
      });
      if (_addressId != null) await _refreshQuote();
    } catch (error) {
      if (mounted) _showFailure(error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _ma(TextEditingController c) => _optional(c)?.toUpperCase();

  /// Khoá để so báo giá đang hiện có còn khớp hai ô mã không.
  String _khoaMa() => '${_ma(_coupon) ?? ''}|${_ma(_shipCoupon) ?? ''}';

  Future<Map<String, dynamic>> _fetchQuote(int id) =>
      _client
          .rpc(
            'quote_checkout',
            params: {
              'p_address_id': id,
              'p_coupon_code': _ma(_coupon),
              'p_ship_coupon_code': _ma(_shipCoupon),
            },
          )
          .single();

  Future<void> _refreshQuote() async {
    final id = _addressId;
    if (id == null || _quoting || _submitting) return;
    _hoanBaoGia?.cancel();
    setState(() {
      _quote = null;
      _quoting = true;
      _error = null;
      _errorCode = null;
      _failedOrderCode = null;
    });
    final requested = _khoaMa();
    try {
      final quote = await _fetchQuote(id);
      if (!mounted) return;
      setState(() {
        _quote = quote;
        if (quote['vnpay_available'] == false) _vnpay = false;
      });
    } catch (error) {
      if (mounted) _showFailure(error);
    } finally {
      if (mounted) setState(() => _quoting = false);
    }
    // Khách gõ tiếp trong lúc đang báo giá: báo giá vừa về là của mã cũ.
    if (mounted && _addressId == id && _khoaMa() != requested) {
      await _refreshQuote();
    }
  }

  Future<void> _submit() async {
    final id = _addressId;
    final displayed = _quote;
    if (_submitting || _quoting || id == null || displayed == null) return;
    setState(() {
      _submitting = true;
      _error = null;
      _errorCode = null;
      _failedOrderCode = null;
    });
    try {
      final coupon = _ma(_coupon);
      final shipCoupon = _ma(_shipCoupon);
      final current = await _fetchQuote(id);
      if (!mounted) return;
      if (current.entries.any((entry) => displayed[entry.key] != entry.value)) {
        setState(() {
          _quote = current;
          if (current['vnpay_available'] == false) _vnpay = false;
          _error = 'Báo giá đã đổi. Hãy xem lại tổng tiền và xác nhận.';
        });
        return;
      }
      final PaymentGateway gateway =
          _vnpay ? const VnpayGateway() : const CodGateway();
      final result = await gateway.start(
        id,
        couponCode: coupon,
        shipCouponCode: shipCoupon,
        note: _optional(_note),
      );
      unawaited(_cart.refresh());
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder:
              (_) => OrderSuccessfulScreen(result: result, gateway: gateway),
        ),
      );
    } catch (error) {
      _cart.refresh();
      if (mounted &&
          error is CheckoutException &&
          error.code == 'CHECKOUT_UNAVAILABLE' &&
          error.orderCode == null) {
        try {
          final latest = await _fetchQuote(id);
          if (mounted && _vnpay && latest['vnpay_available'] != true) {
            _showFailure(const CheckoutException('VNPAY_AMOUNT_OUT_OF_RANGE'));
            return;
          }
        } on PostgrestException catch (quoteError) {
          if (mounted &&
              const {
                'CART_ITEMS_UNAVAILABLE',
                'CART_STOCK_UNAVAILABLE',
              }.contains(quoteError.message)) {
            _showFailure(quoteError);
            return;
          }
        } catch (_) {
          // Giữ lỗi gốc của Edge Function nếu lấy lại báo giá thất bại.
        }
      }
      if (mounted) _showFailure(error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    final colors = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Đặt hàng')),
        body:
            _loading
                ? const Center(child: CircularProgressIndicator())
                : Obx(() {
                  final subtotal = readVnd(_quote?['subtotal_vnd']);
                  final shipping = readVnd(_quote?['shipping_fee_vnd']);
                  final discount = readVnd(_quote?['discount_vnd']);
                  final total = readVnd(_quote?['total_vnd']);
                  // Giữ VNPay khi đang tải hoặc lỗi báo giá để phương thức không tự đổi sang COD.
                  // Chỉ ẩn khi thiết bị không hỗ trợ hoặc máy chủ báo số tiền ngoài giới hạn.
                  final canUseVnpay =
                      VnpayGateway.isSupportedPlatform &&
                      _quote?['vnpay_available'] != false;
                  final payVnpay = _vnpay && canUseVnpay;
                  final locked = _submitting || _quoting;
                  final chosen = _cart.selectedItems;
                  final cartReady =
                      chosen.isNotEmpty && _cart.loadError.value == null;
                  return ListView(
                    padding: EdgeInsets.all(insets.lg),
                    children: [
                      AppPanel(
                        title: 'Sản phẩm (${chosen.length})',
                        children: [
                          if (chosen.isEmpty)
                            const Text(
                              'Chưa chọn sản phẩm nào. Quay lại giỏ để tích món muốn mua.',
                            ),
                          for (final item in chosen) TCartItem(product: item),
                        ],
                      ),
                      SizedBox(height: insets.md),
                      AppPanel(
                        title: 'Địa chỉ giao hàng',
                        children: [
                          if (_addresses.isEmpty)
                            const Text('Tài khoản chưa có địa chỉ giao hàng.')
                          else
                            DropdownButtonFormField<int>(
                              isExpanded: true,
                              value: _addressId,
                              decoration: const InputDecoration(
                                labelText: 'Chọn địa chỉ',
                              ),
                              items: [
                                for (final address in _addresses)
                                  DropdownMenuItem(
                                    value: address['id'] as int,
                                    child: Text(
                                      [
                                        address['receiver_name'],
                                        address['street'],
                                        address['province_name'],
                                      ].join(', '),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged:
                                  locked
                                      ? null
                                      : (id) {
                                        if (id == null) return;
                                        setState(() => _addressId = id);
                                        _refreshQuote();
                                      },
                            ),
                          AppButton(
                            label: 'Quản lý địa chỉ giao hàng',
                            variant: AppButtonVariant.text,
                            onPressed:
                                locked
                                    ? null
                                    : () async {
                                      await Navigator.of(context).push<void>(
                                        MaterialPageRoute(
                                          builder:
                                              (_) => const UserAddressScreen(),
                                        ),
                                      );
                                      if (mounted) await _load();
                                    },
                          ),
                          TextField(
                            controller: _note,
                            enabled: !locked,
                            decoration: const InputDecoration(
                              labelText: 'Ghi chú giao hàng',
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: insets.md),
                      AppPanel(
                        title: 'Phương thức thanh toán',
                        children: [
                          RadioListTile<bool>(
                            contentPadding: EdgeInsets.zero,
                            value: false,
                            groupValue: payVnpay,
                            title: const Text('Thanh toán khi nhận hàng (COD)'),
                            onChanged:
                                locked
                                    ? null
                                    : (_) => setState(() => _vnpay = false),
                          ),
                          if (canUseVnpay)
                            RadioListTile<bool>(
                              contentPadding: EdgeInsets.zero,
                              value: true,
                              groupValue: payVnpay,
                              title: const Text('Thanh toán bằng VNPay'),
                              onChanged:
                                  locked
                                      ? null
                                      : (_) => setState(() => _vnpay = true),
                            ),
                        ],
                      ),
                      SizedBox(height: insets.md),
                      AppPanel(
                        title: 'Tổng thanh toán',
                        children: [
                          _oMa(
                            _shipCoupon,
                            locked,
                            'Mã miễn phí vận chuyển',
                            'VD: FREESHIP',
                            Icons.local_shipping_outlined,
                          ),
                          _oMa(
                            _coupon,
                            locked,
                            'Mã giảm giá sản phẩm',
                            'VD: GIAM20K',
                            Icons.sell_outlined,
                          ),
                          Text(
                            'Mỗi đơn dùng tối đa 2 mã: 1 mã freeship và 1 mã giảm giá sản phẩm.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Wrap(
                            spacing: insets.xs,
                            runSpacing: insets.xs,
                            children: [
                              for (final ma in _maGoiY)
                                ActionChip(
                                  avatar: Icon(ma.$3, size: 18),
                                  label: Text('${ma.$1} · ${ma.$2}'),
                                  onPressed:
                                      locked || _addressId == null
                                          ? null
                                          : () {
                                            (ma.$1 == 'FREESHIP'
                                                    ? _shipCoupon
                                                    : _coupon)
                                                .text = ma.$1;
                                            _hoanBaoGia?.cancel();
                                            _refreshQuote();
                                          },
                                ),
                            ],
                          ),
                          AppButton(
                            label: 'Cập nhật báo giá',
                            variant: AppButtonVariant.secondary,
                            onPressed:
                                locked || _addressId == null
                                    ? null
                                    : _refreshQuote,
                          ),
                          if (_quoting) const LinearProgressIndicator(),
                          if (subtotal != null &&
                              shipping != null &&
                              discount != null &&
                              total != null) ...[
                            _amount(context, 'Tiền hàng', subtotal),
                            _amount(context, 'Phí giao hàng', shipping),
                            if (discount > 0)
                              _amount(
                                context,
                                'Giảm giá',
                                -discount,
                                role: AppPriceRole.discount,
                              ),
                            const Divider(),
                            _amount(
                              context,
                              'Tổng thanh toán',
                              total,
                              role: AppPriceRole.total,
                            ),
                          ],
                        ],
                      ),
                      SizedBox(height: insets.md),
                      if (_cart.loadError.value case final message?)
                        Text(message),
                      if (_error case final message?)
                        Text(message, style: TextStyle(color: colors.error)),
                      if (_errorCode == 'COUPON_INVALID')
                        AppButton(
                          label: 'Bỏ các mã giảm giá',
                          variant: AppButtonVariant.secondary,
                          onPressed:
                              locked
                                  ? null
                                  : () {
                                    _hoanBaoGia?.cancel();
                                    _coupon.clear();
                                    _shipCoupon.clear();
                                    _refreshQuote();
                                  },
                        ),
                      if (_errorCode == 'CART_ITEMS_UNAVAILABLE' ||
                          _errorCode == 'CART_STOCK_UNAVAILABLE')
                        AppButton(
                          label: 'Kiểm tra lại giỏ hàng',
                          onPressed:
                              locked ? null : () => Navigator.of(context).pop(),
                        ),
                      if (_failedOrderCode != null)
                        AppButton(
                          label: 'Xem đơn hàng',
                          onPressed: () => Get.to(() => const OrderScreen()),
                          variant: AppButtonVariant.text,
                        ),
                      AppButton(
                        label:
                            payVnpay ? 'Thanh toán bằng VNPay' : 'Đặt hàng COD',
                        loading: _submitting,
                        onPressed:
                            !locked && cartReady && _quote != null
                                ? _submit
                                : null,
                      ),
                    ],
                  );
                }),
      ),
    );
  }

  void _maDoi() {
    setState(() {
      _quote = null;
      _error = null;
      _errorCode = null;
      _failedOrderCode = null;
    });
    _hoanBaoGia?.cancel();
    _hoanBaoGia = Timer(const Duration(milliseconds: 700), () {
      if (mounted) _refreshQuote();
    });
  }

  Widget _oMa(
    TextEditingController controller,
    bool locked,
    String label,
    String hint,
    IconData icon,
  ) => TextField(
    controller: controller,
    // Chỉ khóa ô nhập khi đặt đơn để bàn phím không đóng giữa các lần báo giá.
    enabled: !_submitting,
    textCapitalization: TextCapitalization.characters,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon:
          controller.text.isEmpty || _submitting
              ? null
              : IconButton(
                tooltip: 'Xoá mã',
                icon: const Icon(Icons.close),
                onPressed: () {
                  controller.clear();
                  _maDoi();
                },
              ),
    ),
    onChanged: (_) => _maDoi(),
  );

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
