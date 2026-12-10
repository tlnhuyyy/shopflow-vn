import 'dart:async';

import 'package:online_shop/features/shop/screens/orders/admin_orders.dart';
import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:online_shop/common/widgets/custom_shapes/appbar/appbar.dart';
import 'package:online_shop/common/widgets/listview/settings_menu_tile.dart';
import 'package:online_shop/common/widgets/listview/user_profile_title.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/primary_header_widget.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/section_heading.dart';
import 'package:online_shop/features/authentication/screens/login/login.dart';
import 'package:online_shop/features/personailization/screens/address/address.dart';
import 'package:online_shop/features/shop/screens/cart/cart.dart';
import 'package:online_shop/features/shop/screens/home/controllers/home_controllers.dart';
import 'package:online_shop/features/shop/screens/orders/order.dart';
import 'package:online_shop/features/shop_2/screens/controller/customer_controller.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final controller = Get.put(CustomerController());
  final _client = Supabase.instance.client;
  late Future<bool> _isAdminFuture = canManageOrders(_client);
  String? _uid;
  StreamSubscription<AuthState>? _authSub;

  Widget _adminMenu() {
    return FutureBuilder<bool>(
      future: _isAdminFuture,
      builder: (context, role) {
        if (role.connectionState != ConnectionState.done || role.data != true) {
          return const SizedBox.shrink();
        }
        return TSettingsMenuTile(
          icon: Icons.admin_panel_settings_outlined,
          title: "Quản trị đơn hàng",
          subTitle: "Xác nhận COD và cập nhật giao hàng",
          onTap: () => Get.to(() => const AdminOrdersScreen()),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    final user = _client.auth.currentUser;
    _uid = user?.id;
    if (user != null) controller.getUserDetail(user.id);
    _authSub = _client.auth.onAuthStateChange.listen((state) {
      final nextUid = state.session?.user.id;
      if (!mounted || nextUid == _uid) return;
      _uid = nextUid;
      setState(() {
        _isAdminFuture = canManageOrders(_client);
      });
      if (nextUid != null) controller.getUserDetail(nextUid);
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            TPrimaryHeader(
              child: Column(
                children: [
                  TAppBar(
                    title: Text(
                      'Tài khoản',
                      style: Theme.of(
                        context,
                      ).textTheme.headlineMedium!.apply(color: Colors.white),
                    ),
                  ),

                  TUserProfileTitle(),
                  const SizedBox(height: TSizes.spaceBetwwenSections),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(TSizes.defaultSpace),
              child: Column(
                children: [
                  const TSectionHeading(
                    title: 'Cài đặt tài khoản',
                    showActionButton: false,
                  ),
                  const SizedBox(height: TSizes.spaceBetwwenItems),

                  TSettingsMenuTile(
                    icon: Iconsax.safe_home_copy,
                    title: "Địa chỉ của tôi",
                    subTitle: "Quản lý địa chỉ giao hàng",
                    onTap: () => Get.to(() => const UserAddressScreen()),
                  ),
                  const SizedBox(height: TSizes.sm),
                  TSettingsMenuTile(
                    icon: Iconsax.shopping_cart_copy,
                    title: "Giỏ hàng của tôi",
                    subTitle: "Thêm, bớt sản phẩm và tiến hành thanh toán",
                    onTap: () => Get.to(() => CartScreen()),
                  ),
                  const SizedBox(height: TSizes.sm),
                  TSettingsMenuTile(
                    icon: Iconsax.bag_tick_copy,
                    title: "Đơn hàng của tôi",
                    subTitle: "Theo dõi đơn đang xử lý và đơn đã hoàn tất",
                    onTap: () => Get.to(() => const OrderScreen()),
                  ),
                  const SizedBox(height: TSizes.sm),

                  _adminMenu(),

                  const SizedBox(height: TSizes.spaceBetwwenSections),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () async {
                        // Chờ xóa xong phiên rồi mới chuyển sang màn đăng nhập.
                        try {
                          await Supabase.instance.client.auth.signOut();
                        } catch (_) {
                          // Token trên máy chủ tự hết hạn sau khi phiên trên máy bị xóa.
                          try {
                            await Supabase.instance.client.auth.signOut(
                              scope: SignOutScope.local,
                            );
                          } catch (_) {}
                        }

                        if (Get.isRegistered<HomeControllers>()) {
                          HomeControllers.instance.user.value = null;
                        }
                        if (Get.isRegistered<CustomerController>()) {
                          CustomerController.instance.user.value = null;
                        }

                        final storage = GetStorage();
                        // Giữ dữ liệu yêu thích chờ đồng bộ khi đổi tài khoản.
                        for (final key in ['UID', 'UserID', 'UserEmail', 'UserName',
                          'UserImage', 'UserPhoneNumber']) {
                          await storage.remove(key);
                        }
                        Get.offAll(() => const LoginScreen());
                      },
                      child: const Text('Đăng xuất'),
                    ),
                  ),


                  const SizedBox(height: TSizes.spaceBetwwenSections * 2.5),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
