class ProductAttributeModel {
  String? name;
  final List<String>? values;

  ProductAttributeModel({this.values, this.name});

  toJson() {
    return {'Name' : name, 'Values': values};
  }

  factory ProductAttributeModel.fromJson(Map<String, dynamic> document) {
    final data = document;

    if (data.isEmpty) return ProductAttributeModel();

    final rawValues = data['Values'] ?? data['values'];
    return ProductAttributeModel(
      name: (data['Name'] ?? data['name'])?.toString() ?? '',
      values:
          rawValues is List
              ? rawValues.map((e) => e.toString()).toList()
              : const [],
    );
  }


}