import 'package:online_shop/utils/formatters/vnd.dart';

class CartItem {
  final int? rowId;
  final String id;
  final String title;
  final String image;
  final int quantity;
  final int price;
  final String? variationID;
  final Map<String, String> variationAttributes;

  /// Món đã chọn để thanh toán (`cart_items.selected`).
  final bool selected;

  /// Giá gốc để gạch ngang. `null` khi không giảm.
  final int? originalPrice;

  /// Tồn kho hiện tại. `null` khi chưa biết.
  final int? stock;

  /// Món ẩn không thể chọn để thanh toán.
  final bool available;

  bool get purchasable => available && (stock == null || stock! > 0);

  CartItem({
    this.rowId,
    required this.id,
    required this.title,
    required this.image,
    required this.quantity,
    required this.price,
    required this.variationAttributes,
    this.variationID,
    this.selected = true,
    this.originalPrice,
    this.stock,
    this.available = true,
  });

  CartItem copyWith({int? quantity, bool? selected}) => CartItem(
    rowId: rowId,
    id: id,
    title: title,
    image: image,
    quantity: quantity ?? this.quantity,
    price: price,
    variationAttributes: variationAttributes,
    variationID: variationID,
    selected: selected ?? this.selected,
    originalPrice: originalPrice,
    stock: stock,
    available: available,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'image': image,
    'quantity': quantity,
    'price': price,
    'variationAttributes': variationAttributes,
    'variationID': variationID,
  };

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
    rowId: readVnd(json['rowId']),
    id: json['id']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    image: json['image']?.toString() ?? '',
    quantity: readVnd(json['quantity']) ?? 0,
    price: readVnd(json['price']) ?? 0,
    variationAttributes:
        (json['variationAttributes'] as Map?)?.map<String, String>(
          (key, value) => MapEntry(key.toString(), value.toString()),
        ) ??
        {},
    variationID: json['variationID']?.toString(),
    selected: json['selected'] != false,
    originalPrice: readVnd(json['originalPrice']),
    stock: readVnd(json['stock']),
    available: json['available'] != false,
  );
}
