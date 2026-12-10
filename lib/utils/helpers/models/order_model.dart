import '../../formatters/vnd.dart';
import 'address_model.dart';

class OrderModel {
  final int? id;
  final String? orderID;
  final String? userID;
  final String? orderStatus;
  final String? paymentMethod;
  final String? paymentStatus;
  final bool requiresManualReview;
  final String? manualReviewReason;
  final List<AddressModel> shippingAddress;
  final List<AddressModel> billingAddress;
  final int? totalPrice;
  final int? subTotal;
  final int? shippingCost;
  final int? taxFee;
  final int discount;
  final String? currencySymbol;
  final DateTime? orderDate;
  final DateTime? expiresAt;
  final List<dynamic> products;
  final String? couponCode;
  final String? shipCouponCode;
  final String? note;

  OrderModel({
    this.id,
    this.orderID,
    this.userID,
    this.orderStatus,
    this.paymentMethod,
    this.paymentStatus,
    this.requiresManualReview = false,
    this.manualReviewReason,
    required this.shippingAddress,
    required this.billingAddress,
    this.totalPrice,
    this.shippingCost,
    this.taxFee,
    this.discount = 0,
    this.currencySymbol,
    this.orderDate,
    this.expiresAt,
    required this.products,
    this.couponCode,
    this.shipCouponCode,
    this.note,
    this.subTotal,
  });

  static List<AddressModel> _addresses(Object? value) {
    final addresses =
        value is Map
            ? [value]
            : value is List
            ? value
            : const [];
    return addresses
        .whereType<Map>()
        .map(
          (address) => AddressModel.fromJson({
            'id': address['id']?.toString() ?? '',
            'name': address['receiver_name'] ?? address['name'] ?? '',
            'phone': address['phone'] ?? '',
            'street': address['street'] ?? '',
            'postalCode': address['postalCode'] ?? '',
            'city': address['district_name'] ?? address['city'] ?? '',
            'state': address['province_name'] ?? address['state'] ?? '',
            'country': address['country'] ?? 'Việt Nam',
            'province_code': address['province_code'],
            'ward_code': address['ward_code'],
            'ward_name': address['ward_name'],
            'is_default': address['is_default'],
          }),
        )
        .toList();
  }

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final items = json['order_items'] as List?;
    return OrderModel(
      id: readVnd(json['id']),
      orderID: (json['order_code'] ?? json['orderID'])?.toString(),
      userID: (json['user_id'] ?? json['userID'])?.toString(),
      orderStatus: (json['status'] ?? json['orderStatus'])?.toString(),
      paymentMethod: (json['method'] ?? json['paymentMethod'])?.toString(),
      paymentStatus:
          (json['payment_status'] ?? json['paymentStatus'])?.toString(),
      requiresManualReview: json['requires_manual_review'] == true,
      manualReviewReason: json['manual_review_reason'] as String?,
      shippingAddress: _addresses(
        json['shipping_address'] ?? json['shippingAddress'],
      ),
      billingAddress: _addresses(json['billingAddress']),
      totalPrice: readVnd(json['total_vnd'] ?? json['totalPrice']),
      subTotal: readVnd(json['subtotal_vnd'] ?? json['subTotal']),
      shippingCost: readVnd(json['shipping_fee_vnd'] ?? json['shippingCost']),
      taxFee: readVnd(json['taxFee']),
      discount: readVnd(json['discount_vnd']) ?? 0,
      currencySymbol: 'VND',
      orderDate: DateTime.tryParse(
        (json['created_at'] ?? json['orderDate'])?.toString() ?? '',
      ),
      expiresAt: DateTime.tryParse(json['expires_at']?.toString() ?? ''),
      products:
          items
              ?.map(
                (item) => {
                  'id': item['product_id']?.toString(),
                  'title': item['product_name'],
                  'price': readVnd(item['unit_price_vnd']),
                  'quantity': item['quantity'],
                  'variationLabel': item['variation_label'],
                },
              )
              .toList() ??
          (json['products'] as List? ?? [])
              .whereType<Map>()
              .map((item) => {...item, 'price': readVnd(item['price']) ?? 0})
              .toList(),
      couponCode: (json['coupon_code'] ?? json['couponCode'])?.toString(),
      shipCouponCode:
          (json['ship_coupon_code'] ?? json['shipCouponCode'])?.toString(),
      note: json['note']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'orderID': orderID,
    'userID': userID,
    'orderStatus': orderStatus,
    'paymentMethod': paymentMethod,
    'paymentStatus': paymentStatus,
    'shippingAddress': shippingAddress.map((e) => e.toJson()).toList(),
    'billingAddress': billingAddress.map((e) => e.toJson()).toList(),
    'totalPrice': totalPrice,
    'shippingCost': shippingCost,
    'taxFee': taxFee,
    'currencySymbol': currencySymbol,
    'orderDate': orderDate?.toIso8601String(),
    'products': products,
    'couponCode': couponCode,
    'shipCouponCode': shipCouponCode,
    'note': note,
    'subTotal': subTotal,
  };
}
