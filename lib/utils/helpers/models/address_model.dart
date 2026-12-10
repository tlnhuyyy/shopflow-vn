class AddressModel {
  final String id;
  final String name;
  final String phone;
  final String street;
  final String postalCode;
  final String city;
  final String state;
  final String country;
  final String? provinceCode;
  final String? wardCode;
  final bool isDefault;
  final String? wardName;

  AddressModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.street,
    required this.postalCode,
    required this.city,
    required this.state,
    required this.country,
    this.provinceCode,
    this.wardCode,
    this.isDefault = false,
    this.wardName,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'street': street,
    'postalCode': postalCode,
    'city': city,
    'state': state,
    'country': country,
    'province_code': provinceCode,
    'ward_code': wardCode,
    'ward_name': wardName,
    'is_default': isDefault,
  };

  factory AddressModel.fromJson(Map<String, dynamic> json) => AddressModel(
    id: json['id']?.toString() ?? '',
    name: (json['receiver_name'] ?? json['name'])?.toString() ?? '',
    phone: json['phone']?.toString() ?? '',
    street: json['street']?.toString() ?? '',
    postalCode: json['postalCode']?.toString() ?? '',
    city: (json['district_name'] ?? json['city'])?.toString() ?? '',
    state: (json['province_name'] ?? json['state'])?.toString() ?? '',
    country: json['country']?.toString() ?? 'Việt Nam',
    provinceCode: json['province_code']?.toString(),
    wardCode: json['ward_code']?.toString(),
    isDefault: json['is_default'] == true,
    wardName: json['ward_name']?.toString(),
  );
}
