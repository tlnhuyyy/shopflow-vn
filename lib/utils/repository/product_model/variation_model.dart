import 'package:online_shop/utils/formatters/vnd.dart';
import 'package:get/get_rx/get_rx.dart';

class ProductVariantionsModel {
  final String id;
  String sku;
  Rx<String> image;
  String description;
  int price;
  int salePrice;
  int get effectivePrice => salePrice > 0 ? salePrice : price;
  int stock;
  int soldQuantity;
  Map<String, String> attributesValues;
  bool? isDefault;

  ProductVariantionsModel({
    required this.id,
    this.sku = '',
    String image = '',
    this.description = '',
    this.price = 0,
    this.salePrice = 0,
    this.stock = 0,
    this.soldQuantity = 0,
    required this.attributesValues,
    this.isDefault = false
  }) : image = image.obs;

  static ProductVariantionsModel empty() => ProductVariantionsModel(id: '', attributesValues: {});

factory ProductVariantionsModel.fromJson(Map<String, dynamic> json) {
  Map<String, String> attributes = {};

  final attrJson = json['attributes'] ?? json['attributesValues'] ?? json['attributesValue']; // Các khóa cũ vẫn được hỗ trợ.

  if (attrJson != null) {
    if (attrJson is Map) {
      attrJson.forEach((key, value) {
        attributes[key.toString()] = value.toString();
      });
    }
  }


  return ProductVariantionsModel(
    id: json['id']?.toString() ?? '',
    sku: (json['sku'] ?? json['label'])?.toString() ?? '',
    image: json['image']?.toString() ?? '',
    description: json['description']?.toString() ?? '',
    price: readVnd(json['price_vnd'] ?? json['price']) ?? 0,
    salePrice: readVnd(json['salesPrice']) ?? 0,
    stock: readVnd(json['stock']) ?? 0,
    soldQuantity: readVnd(json['soldQuantity']) ?? 0,
    attributesValues: attributes,
    isDefault: json['isDefault'] == true || json['is_default'] == true,
  );
}


  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sku': sku,
      'image': image.value,
      'description': description,
      'price': price,
      'salesPrice': salePrice,
      'stock': stock,
      'soldQuantity': soldQuantity,
      'attributesValues': attributesValues,
      'isDefault': isDefault,
    };
  }
}
