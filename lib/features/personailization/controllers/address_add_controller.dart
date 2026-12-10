import 'package:get/get.dart';
import 'package:online_shop/utils/helpers/models/address_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AddressAddController extends GetxController {
  static AddressAddController get instance => Get.find();

  final _client = Supabase.instance.client;

  String get _userId => _client.auth.currentUser?.id ??
      (throw const FormatException('Vui lòng đăng nhập để lưu địa chỉ.'));

  Future<List<AddressModel>> getAddresses() async {
    final rows = await _client.from('addresses').select().eq('user_id', _userId)
        .order('is_default', ascending: false).order('id');
    return rows.map(AddressModel.fromJson).toList();
  }

  Future<List<Map<String, dynamic>>> getProvinces() =>
      _client.from('shipping_provinces').select('province_code,province_name,can_ship')
          .order('province_name');

  Future<List<Map<String, dynamic>>> getWards(String provinceCode) async {
    final wards = <Map<String, dynamic>>[];
    const pageSize = 500;
    for (var start = 0; ; start += pageSize) {
      final page = await _client.from('shipping_areas')
          .select('ward_code,ward_name,district_name')
          .eq('province_code', provinceCode)
          .order('district_name').order('ward_name').order('ward_code')
          .range(start, start + pageSize - 1);
      wards.addAll(page);
      if (page.length < pageSize) return wards;
    }
  }

  Future<void> saveAddress({
    String? id,
    required String name,
    required String phone,
    required String street,
    required String wardCode,
  }) async {
    await _client.rpc('save_shipping_address', params: {
      'p_address_id': id,
      'p_receiver_name': name,
      'p_phone': phone,
      'p_street': street,
      'p_ward_code': wardCode,
    });
  }

  Future<void> saveDefaultAddressId(String id) async {
    await _client.rpc('set_default_address', params: {'p_address_id': id});
  }

  Future<void> deleteAddress(String id) async {
    await _client.rpc('delete_shipping_address', params: {'p_address_id': id});
  }

  static String errorMessage(Object error) {
    if (error is PostgrestException && error.message == 'SHIPPING_FEE_UNAVAILABLE') {
      return 'Tỉnh/thành này chưa có biểu phí giao hàng.';
    }
    if (error is FormatException) return error.message;
    return 'Không thể cập nhật địa chỉ. Vui lòng thử lại.';
  }
}
