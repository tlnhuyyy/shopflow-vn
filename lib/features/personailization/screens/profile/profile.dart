import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:online_shop/common/widgets/custom_shapes/appbar/appbar.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/section_heading.dart';
import 'package:online_shop/features/shop/products/widgets/profile_menu.dart';
import 'package:online_shop/features/shop/screens/home/controllers/home_controllers.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/helpers/models/customer_model.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.customerModel});

  final CustomerModel customerModel;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Uint8List? _pickedImage;
  String? _uploadedImageUrl;
  bool _isUploading = false;
  bool _picking = false;
  bool _editing = false;
  late String _name = widget.customerModel.customerName ?? '';
  late String _phone = widget.customerModel.customerPhoneNumber ?? '';

  final SupabaseClient supabase = Supabase.instance.client;

  Future<void> _editField({required bool isPhone}) async {
    final userId = supabase.auth.currentUser?.id;
    if (_editing || userId == null || userId != widget.customerModel.customerID) return;
    final column = isPhone ? 'phone' : 'full_name';
    final title = isPhone ? 'Số điện thoại' : 'Họ và tên';
    final currentValue = isPhone ? _phone : _name;
    final form = GlobalKey<FormState>();
    var input = currentValue;
    setState(() => _editing = true);
    try {
      final value = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Form(
            key: form,
            child: TextFormField(
              autofocus: true,
              initialValue: currentValue,
              keyboardType: isPhone ? TextInputType.phone : TextInputType.name,
              decoration: InputDecoration(labelText: title),
              onChanged: (value) => input = value.trim(),
              validator: (value) => !isPhone && (value?.trim().isEmpty ?? true)
                  ? 'Vui lòng nhập họ và tên.'
                  : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(dialogContext, input);
                }
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      );
      if (!mounted || value == null || supabase.auth.currentUser?.id != userId) return;

      final row = await supabase
          .from('profiles')
          .update({column: value.isEmpty ? null : value})
          .eq('id', userId)
          .select(column)
          .single();
      if (!mounted || supabase.auth.currentUser?.id != userId) return;
      final saved = row[column] as String? ?? '';
      setState(() {
        if (isPhone) {
          _phone = saved;
        } else {
          _name = saved;
        }
      });
      if (!isPhone && Get.isRegistered<HomeControllers>()) {
        unawaited(HomeControllers.instance.getUser(userId));
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu thông tin tài khoản.')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể lưu thông tin. Vui lòng thử lại.')),
        );
      }
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  Future<void> _pickAndUploadImage() async {
    if (_picking || _isUploading) return;
    _picking = true;
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery);
      if (pickedFile == null || !mounted) return;
      final bytes = await pickedFile.readAsBytes();
      if (!mounted) return;
      final extension = pickedFile.name.split('.').last.toLowerCase();
      setState(() => _pickedImage = bytes);
      await _uploadImage(bytes, extension);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể đọc ảnh.')),
        );
      }
    } finally {
      _picking = false;
    }
  }

  Future<void> _uploadImage(Uint8List imageBytes, String extension) async {
    setState(() {
      _isUploading = true;
    });

    final user = supabase.auth.currentUser;
    if (user == null) {
      setState(() => _isUploading = false);
      return;
    }
    final suffix = RegExp(r'^[a-z0-9]{1,6}$').hasMatch(extension) ? '.$extension' : '';
    final fileName = '${user.id}/${DateTime.now().microsecondsSinceEpoch}$suffix';
    final storage = GetStorage();
    try {
      await supabase.storage.from('avatars').uploadBinary(fileName, imageBytes);

      final publicUrl = supabase.storage.from('avatars').getPublicUrl(fileName);

      await supabase.from('profiles').update({'avatar_url': publicUrl}).eq('id', user.id);

      await storage.write('UserImage', publicUrl);
      if (!mounted) return;
      setState(() {
        _uploadedImageUrl = publicUrl;
        _isUploading = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không thể cập nhật ảnh đại diện.')));
      setState(() {
        _pickedImage = null;
        _isUploading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatar = _uploadedImageUrl ?? widget.customerModel.customerImage;
    final hasNetworkAvatar =
        _uploadedImageUrl != null ||
        (_pickedImage == null && avatar != null && avatar.isNotEmpty);
    final ImageProvider displayedImage =
        _uploadedImageUrl != null
            ? NetworkImage(_uploadedImageUrl!)
            : _pickedImage != null
                ? MemoryImage(_pickedImage!)
                : (avatar != null && avatar.isNotEmpty
                    ? NetworkImage(avatar)
                    : const AssetImage(TImages.appLightLogo));

    return Scaffold(
      appBar: const TAppBar(title: Text('Tài khoản'), showBackArrrow: true),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(TSizes.defaultSpace),
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundImage: displayedImage,
                      onBackgroundImageError:
                          hasNetworkAvatar ? (_, __) {} : null,
                    ),
                    const SizedBox(height: 8),
                    _isUploading
                        ? const CircularProgressIndicator()
                        : TextButton(
                          onPressed: _pickAndUploadImage,
                          child: const Text('Đổi ảnh đại diện'),
                        ),
                  ],
                ),
              ),

              const SizedBox(height: TSizes.spaceBetwwenItems / 2),
              const Divider(),
              const SizedBox(height: TSizes.spaceBetwwenItems),

              const TSectionHeading(
                title: 'Thông tin tài khoản',
                showActionButton: false,
              ),
              const SizedBox(height: TSizes.spaceBetwwenItems),

              TProfileMenuTitle(
                title: 'Họ và tên',
                value: _name,
                onPressed: _editing ? null : () => _editField(isPhone: false),
              ),

              const SizedBox(height: TSizes.spaceBetwwenItems),
              const Divider(),
              const SizedBox(height: TSizes.spaceBetwwenItems),

              const TSectionHeading(
                title: 'Thông tin cá nhân',
                showActionButton: false,
              ),

              const SizedBox(height: TSizes.spaceBetwwenItems),

              // Supabase Auth yêu cầu xác nhận qua địa chỉ email mới.
              TProfileMenuTitle(
                title: 'E-mail',
                value: widget.customerModel.customerEmail ?? '',
                showActionButton: false,
              ),
              TProfileMenuTitle(
                title: 'Số điện thoại',
                value: _phone,
                onPressed: _editing ? null : () => _editField(isPhone: true),
              ),
              // Xóa tài khoản trong auth.users cần quyền service_role ở backend.
            ],
          ),
        ),
      ),
    );
  }
}
