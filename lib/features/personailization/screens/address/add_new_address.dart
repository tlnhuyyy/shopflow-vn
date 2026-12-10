import 'package:flutter/material.dart';
import 'package:online_shop/utils/helpers/models/address_model.dart';
import '../../controllers/address_add_controller.dart';

class AddNewAddressScreen extends StatefulWidget {
  const AddNewAddressScreen({super.key, this.address});

  final AddressModel? address;

  @override
  State<AddNewAddressScreen> createState() => _AddNewAddressScreenState();
}

class _AddNewAddressScreenState extends State<AddNewAddressScreen> {
  final _controller = AddressAddController.instance;
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.address?.name);
  late final _phone = TextEditingController(text: widget.address?.phone);
  late final _street = TextEditingController(text: widget.address?.street);
  late final _provinces = _controller.getProvinces();
  String? _province;
  String? _ward;
  Future<List<Map<String, dynamic>>>? _wards;
  bool _canShip = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _provinces.then((provinces) {
      if (!mounted || _province != null) return;
      final address = widget.address;
      if (address == null) return;
      for (final region in provinces) {
        if (region['province_code'] == address.provinceCode) {
          _selectProvince(region, ward: address.wardCode);
          break;
        }
      }
    }, onError: (Object _) {});
  }

  void _selectProvince(Map<String, dynamic> region, {String? ward}) {
    final code = region['province_code'] as String;
    setState(() {
      _error = null;
      _province = code;
      _canShip = region['can_ship'] == true;
      _ward = _canShip ? ward : null;
      _wards = _canShip ? _controller.getWards(code) : null;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _street.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ward = _ward;
    if (!_canShip || ward == null || !_form.currentState!.validate()) return;
    setState(() { _saving = true; _error = null; });
    try {
      await _controller.saveAddress(
        id: widget.address?.id,
        name: _name.text,
        phone: _phone.text,
        street: _street.text,
        wardCode: ward,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = AddressAddController.errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(TextEditingController controller, String label, {TextInputType? keyboard}) =>
      TextFormField(
        controller: controller,
        enabled: !_saving,
        keyboardType: keyboard,
        decoration: InputDecoration(labelText: label),
        validator: (value) => (value ?? '').trim().isEmpty ? 'Vui lòng nhập thông tin.' : null,
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.address == null ? 'Thêm địa chỉ' : 'Sửa địa chỉ')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _field(_name, 'Người nhận'),
          _field(_phone, 'Số điện thoại', keyboard: TextInputType.phone),
          _field(_street, 'Số nhà, tên đường'),
          const SizedBox(height: 16),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _provinces,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('Không thể tải danh mục giao hàng.');
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final regions = snapshot.data!;
              if (regions.isEmpty) return const Text('Cửa hàng chưa cấu hình khu vực giao hàng.');
              return DropdownButtonFormField<String>(
                value: _province,
                decoration: const InputDecoration(labelText: 'Tỉnh/thành phố'),
                isExpanded: true,
                items: [
                  for (final region in regions)
                    DropdownMenuItem(value: region['province_code'] as String, child: Text(region['province_name'] as String)),
                ],
                onChanged: _saving ? null : (code) {
                  if (code != null) _selectProvince(regions.firstWhere((r) => r['province_code'] == code));
                },
              );
            },
          ),
          if (_province != null && !_canShip)
            const Text('Tỉnh/thành này chưa có biểu phí giao hàng. Vui lòng chọn địa chỉ khác.'),
          if (_wards != null)
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _wards,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
                if (snapshot.hasError) return const Text('Không thể tải danh sách phường/xã.');
                final wards = snapshot.data ?? [];
                if (wards.isEmpty) return const Text('Khu vực này chưa có phường/xã giao hàng.');
                final selected = wards.any((item) => item['ward_code'] == _ward) ? _ward : null;
                return DropdownButtonFormField<String>(
                  key: ValueKey(_province),
                  value: selected,
                  decoration: const InputDecoration(labelText: 'Phường/xã và quận/huyện'),
                  isExpanded: true,
                  items: [
                    for (final item in wards)
                      DropdownMenuItem(
                        value: item['ward_code'] as String,
                        child: Text([
                          item['ward_name'] as String,
                          if ((item['district_name'] as String).isNotEmpty) item['district_name'] as String,
                        ].join(', '), overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  validator: (code) => code == null ? 'Chọn phường/xã.' : null,
                  onChanged: _saving ? null : (code) => setState(() => _ward = code),
                );
              },
            ),
          if (_error case final error?) Text(error),
          const SizedBox(height: 16),
          FilledButton(onPressed: _saving || !_canShip || _ward == null ? null : _save, child: const Text('Lưu địa chỉ')),
        ],
      ),
    ),
  );
}
