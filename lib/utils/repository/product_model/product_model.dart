import 'package:collection/collection.dart';
import 'package:online_shop/utils/formatters/vnd.dart';

import 'package:online_shop/utils/repository/product_model/attributes_model.dart';
import 'package:online_shop/utils/repository/product_model/brand_model.dart';
import 'package:online_shop/utils/repository/product_model/variation_model.dart';

class ProductModel {
  final String? id;
  final String? sku;
  final bool? isFeatured;
  final String? title;
  final BrandModel? brand;
  final List<ProductVariantionsModel>? variation;
  ProductVariantionsModel? get preferredVariation =>
      variation?.firstWhereOrNull((variant) => variant.isDefault == true) ??
      variation?.firstOrNull;
  final String? description;
  final String? productType;
  final int? stock;
  final int? price;
  final List<String>? images;
  final int? salesPrice;
  int get effectivePrice => salesPrice ?? price ?? 0;
  final String? thumbnail;
  final List<ProductAttributeModel>? productAttributes;
  final DateTime? date;
  final String? offerValue;
  final double? rating;
  final int ratingCount;

  /// Thông tin mùi hương từ `products.scent`, có thể là `null` nếu chưa nhập dữ liệu.
  final Map<String, dynamic>? scent;

  ProductModel({
    this.id,
    this.sku,
    this.isFeatured,
    this.title,
    this.brand,
    this.variation,
    this.description,
    this.productType,
    this.stock,
    this.price,
    this.images,
    this.salesPrice,
    this.thumbnail,
    this.productAttributes,
    this.date,
    this.offerValue,
    this.rating,
    this.ratingCount = 0,
    this.scent,
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'sku': sku ?? '',
    'is_featured': isFeatured ?? false,
    'title': title ?? '',
    'brand': brand?.toJson(),
    'variation': variation?.map((v) => v.toJson()).toList() ?? [],
    'description': description ?? '',
    'scent': scent,
    'product_type': productType ?? '',
    'stock': stock ?? 0,
    'price': price ?? 0,
    'images': images ?? [],
    'sales_price': salesPrice,
    'price_vnd': price,
    'sale_price_vnd': salesPrice,
    'thumbnail': thumbnail ?? '',
    'product_attributes':
        productAttributes?.map((a) => a.toJson()).toList() ?? [],
    'created_at': date?.toIso8601String() ?? DateTime.now().toIso8601String(),
    'offerValue': offerValue,
    'rating_avg': rating ?? 0.0,
    'rating_count': ratingCount,
  };
  factory ProductModel.fromJson(Map<String, dynamic> json) {
    final rawBrand = json['brands'] ?? json['brand'];
    final rawVariations = json['product_variations'] ?? json['variation'];
    final rawAttributes = json['product_attributes'];
    final parsedAttributes =
        rawAttributes is List
            ? rawAttributes
                .whereType<Map>()
                .map(
                  (a) => ProductAttributeModel.fromJson(
                    Map<String, dynamic>.from(a),
                  ),
                )
                .toList()
            : <ProductAttributeModel>[];
    final rawCreatedAt = json['created_at']?.toString();
    return ProductModel(
      id: json['id']?.toString(),
      sku: json['sku']?.toString(),
      isFeatured: json['is_featured'] == true,
      title: json['title']?.toString(),
      brand:
          rawBrand is Map && rawBrand.isNotEmpty
              ? BrandModel.fromJson(Map<String, dynamic>.from(rawBrand))
              : null,
      variation:
          rawVariations is List
              ? rawVariations
                  .whereType<Map>()
                  .map(
                    (v) => ProductVariantionsModel.fromJson(
                      Map<String, dynamic>.from(v),
                    ),
                  )
                  .toList()
              : [],
      description: json['description']?.toString(),
      scent:
          json['scent'] is Map
              ? Map<String, dynamic>.from(json['scent'] as Map)
              : null,
      productType: json['product_type']?.toString(),
      stock:
          json['stock'] is int
              ? json['stock'] as int
              : int.tryParse(json['stock']?.toString() ?? '') ?? 0,
      price: readVnd(json['price_vnd'] ?? json['price']) ?? 0,
      images:
          json['images'] is List
              ? (json['images'] as List).whereType<String>().toList()
              : [],
      salesPrice:
          json.containsKey('price_vnd')
              ? readVnd(json['sale_price_vnd'])
              : _legacySalePrice(json['sales_price']),
      thumbnail: (json['thumbnail_url'] ?? json['thumbnail'])?.toString(),
      productAttributes:
          parsedAttributes.isNotEmpty
              ? parsedAttributes
              : _attributesFromVariations(rawVariations),
      date:
          rawCreatedAt != null
              ? DateTime.tryParse(rawCreatedAt) ?? DateTime.now()
              : DateTime.now(),
      offerValue: json['offerValue']?.toString(),
      rating:
          double.tryParse(
            (json['rating_avg'] ?? json['rating'] ?? '').toString(),
          ) ??
          0.0,
      ratingCount: readVnd(json['rating_count']) ?? 0,
    );
  }
  static int? _legacySalePrice(Object? raw) {
    final sale = readVnd(raw);
    return sale != null && sale > 0 ? sale : null;
  }

  static List<ProductAttributeModel> _attributesFromVariations(Object? rows) {
    if (rows is! List) return [];
    final groups = <String, Set<String>>{};
    for (final row in rows.whereType<Map>()) {
      final attributes = row['attributes'] ?? row['attributesValues'];
      if (attributes is! Map) continue;
      for (final entry in attributes.entries) {
        groups
            .putIfAbsent(entry.key.toString(), () => <String>{})
            .add(entry.value.toString());
      }
    }
    return [
      for (final group in groups.entries)
        ProductAttributeModel(name: group.key, values: group.value.toList()),
    ];
  }
}
