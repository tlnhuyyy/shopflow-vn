import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:online_shop/utils/constants/env_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:online_shop/features/personailization/controllers/address_add_controller.dart';
import 'package:online_shop/features/shop/products/controller/product_controller.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_controller.dart';
import 'package:online_shop/features/shop/screens/home/controllers/home_controllers.dart';
import 'package:online_shop/features/shop/screens/wishlists/controller/whishlist_controller.dart';
import 'package:online_shop/features/shop_2/screens/controller/customer_controller.dart';
import 'package:online_shop/utils/constants/json_service.dart';
import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await JsonService().loadJson();
  await GetStorage.init();

  try {
    final url = Uri.tryParse(EnvConfig.supabaseUrl);
    if (url == null || url.host.isEmpty || (url.scheme != 'https' && url.scheme != 'http') ||
        EnvConfig.supabaseAnonKey.trim().isEmpty) {
      throw const FormatException('Missing Supabase configuration');
    }
    await Supabase.initialize(
      url: EnvConfig.supabaseUrl,
      anonKey: EnvConfig.supabaseAnonKey,
    );
  } catch (e) {
    debugPrint('Supabase initialization failed: ' + e.runtimeType.toString());
    runApp(const ConfigurationErrorApp());
    return;
  }

  Get.put(ProductController());
  Get.put(HomeControllers());
  Get.put(CustomerController());
  Get.put(CartController(), permanent: true);
  Get.put(WishlistController(), permanent: true);
  Get.put(AddressAddController());

  runApp(const App());
}
