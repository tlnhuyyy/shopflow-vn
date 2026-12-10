import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:get/get.dart';
import 'package:online_shop/features/shop/screens/settings/settings.dart';
import 'package:online_shop/features/shop/screens/store/store.dart';
import 'package:online_shop/features/shop/screens/wishlists/wishlists.dart';
import 'package:online_shop/features/shop_2/screens/home/home_2.dart';

class NavigationMenu extends StatelessWidget {
  const NavigationMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(NaviagtionController());
    return Scaffold(
      bottomNavigationBar: Obx(
        () => NavigationBar(
          height: 80,
          elevation: 0,
          selectedIndex: controller.selectedIndex.value,
          onDestinationSelected: (index) => controller.selectedIndex.value = index,
          // Dùng nền trung tính để thanh điều hướng không lấn màu ảnh sản phẩm.
          backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
          indicatorColor: Theme.of(context).colorScheme.secondaryContainer,
          destinations: const [
          NavigationDestination(icon: Icon(Iconsax.home_1_copy), label: 'Trang chủ'),
          NavigationDestination(icon: Icon(Iconsax.shop_copy), label: 'Cửa hàng'),
          NavigationDestination(icon: Icon(Iconsax.heart_copy), label: 'Yêu thích'),
          NavigationDestination(icon: Icon(Iconsax.user_copy), label: 'Tài khoản'),
        ]),
      ),
      body: Obx(() => controller.screens[controller.selectedIndex.value]),
    );
  }
}

class NaviagtionController extends GetxController {
  final Rx<int> selectedIndex = 0.obs;


  final screens = [const HomeScreen_2(),  StoreScreen(), const FavouriteScreen(), const SettingsScreen()];
}
