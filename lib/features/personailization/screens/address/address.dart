import 'package:flutter/material.dart';
import 'package:online_shop/utils/helpers/models/address_model.dart';
import '../../controllers/address_add_controller.dart';
import 'add_new_address.dart';
import 'widgets/single_address.dart';

class UserAddressScreen extends StatefulWidget {
  const UserAddressScreen({super.key});

  @override
  State<UserAddressScreen> createState() => _UserAddressScreenState();
}

class _UserAddressScreenState extends State<UserAddressScreen> {
  final _controller = AddressAddController.instance;
  late Future<List<AddressModel>> _addresses = _controller.getAddresses();
  bool _updating = false;

  void _reload() => setState(() => _addresses = _controller.getAddresses());

  Future<void> _edit([AddressModel? address]) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddNewAddressScreen(address: address)),
    );
    if (mounted && changed == true) _reload();
  }

  Future<void> _update(Future<void> Function() action) async {
    if (_updating) return;
    setState(() => _updating = true);
    try {
      await action();
      if (mounted) _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AddressAddController.errorMessage(error))),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _delete(AddressModel address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa địa chỉ này?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Hủy')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Xóa')),
        ],
      ),
    );
    if (mounted && confirmed == true) await _update(() => _controller.deleteAddress(address.id));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Địa chỉ giao hàng')),
    floatingActionButton: FloatingActionButton(onPressed: _updating ? null : () => _edit(), child: const Icon(Icons.add)),
    body: FutureBuilder<List<AddressModel>>(
      future: _addresses,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) {
          return Center(child: TextButton(onPressed: _reload, child: Text(AddressAddController.errorMessage(snapshot.error!))));
        }
        final addresses = snapshot.data!;
        if (addresses.isEmpty) return const Center(child: Text('Chưa có địa chỉ giao hàng.'));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in addresses) ...[
              GestureDetector(
                onTap: _updating ? null : () => _update(() => _controller.saveDefaultAddressId(address.id)),
                child: TSingleAddress(address: address, selectedAddress: address.isDefault),
              ),
              Wrap(
                children: [
                  if (!address.isDefault)
                    TextButton(onPressed: _updating ? null : () => _update(() => _controller.saveDefaultAddressId(address.id)),
                        child: const Text('Đặt làm mặc định')),
                  TextButton(onPressed: _updating ? null : () => _edit(address), child: const Text('Sửa')),
                  TextButton(onPressed: _updating ? null : () => _delete(address), child: const Text('Xóa')),
                ],
              ),
            ],
          ],
        );
      },
    ),
  );
}
