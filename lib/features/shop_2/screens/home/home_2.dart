import 'package:flutter/material.dart';
import 'package:online_shop/features/shop/screens/cart/cart.dart';
import 'package:online_shop/common/widgets/app/app_section_heading.dart';
import 'package:online_shop/common/widgets/app/app_transitions.dart';
import 'package:online_shop/features/shop/screens/store/store.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_times.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/t_promo_slider.dart';
import 'package:online_shop/features/maintenence_mode/maintenence_mode.dart';
import 'package:online_shop/features/shop/screens/home/widgets/cart_menu.dart';
import 'package:online_shop/features/shop/screens/search_screen/search_screen.dart';
import 'package:online_shop/features/shop/screens/store/controller/store_controller.dart';
import 'package:online_shop/features/shop_2/screens/controller/customer_controller.dart';
import 'package:online_shop/features/shop_2/screens/controller/qr_code_controller.dart';
import 'package:online_shop/features/shop_2/screens/home/widgets/qr_code_scanner.dart';
import 'package:online_shop/features/shop_2/screens/home/widgets/home_deals.dart';
import 'package:online_shop/navigation_menu.dart';
import 'package:online_shop/features/shop_2/screens/home/widgets/t_tab_bar_view_cat.dart';
import 'package:online_shop/features/shop/screens/home/controllers/home_controllers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HomeScreen_2 extends StatefulWidget {
  const HomeScreen_2({super.key});

  @override
  State<HomeScreen_2> createState() => _HomeScreen_2State();
}

class _HomeScreen_2State extends State<HomeScreen_2> {
  final StoreController storeController = Get.put(StoreController());
  final QrCodeController qrCodeController = Get.put(QrCodeController());
  final homeController = Get.put(HomeControllers());
  final customerController = Get.put(CustomerController());

  final storage = GetStorage();

  @override
  void initState() {
    super.initState();
    // StoreController đã tải trang đầu trong `onInit`. Tải thêm ở đây có thể làm lần phân trang sau bỏ sót sản phẩm.
    final account = Supabase.instance.client.auth.currentUser;
    if (account != null) {
      homeController.getUser(account.id);
      customerController.getUserDetail(account.id);
    }
    homeController.getAppMaintenenceEnabled().then((enabled) {
      if (mounted && enabled) Get.offAll(() => const MaintenenceModeScreen());
    });
    homeController.getAppCurrencySymbol().then((value) {
      if (mounted) storage.write('currency_symbol', value);
    });
  }

  /// Đổi tab nếu đang ở NavigationMenu. Nếu mở Trang chủ riêng thì mở màn Cửa hàng.
  void _openStore() {
    if (Get.isRegistered<NaviagtionController>()) {
      Get.find<NaviagtionController>().selectedIndex.value = 1;
    } else {
      Get.to(() => StoreScreen());
    }
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Chào buổi sáng';
    if (hour < 17) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final insets = AppInsets.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Obx(() {
          final currentUid = Supabase.instance.client.auth.currentUser?.id;
          final profile = homeController.user.value;
          final name =
              currentUid != null && profile?.customerID == currentUid
                  ? profile?.customerName
                  : null;
          return Text(name == null || name.isEmpty ? _getGreeting() : name);
        }),
        actions: [
          TCartCounterIcon(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const CartScreen()),
            ),
            iconColor: theme.colorScheme.primary,
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.all(insets.lg),
        children: [
          AppTransitions.rise(
            context,
            delay: AppTimes.fast,
            Row(
              spacing: insets.sm,
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      minimumSize: const Size(0, AppInsets.minTouchTarget),
                      padding: EdgeInsets.symmetric(horizontal: insets.md),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.search),
                    label: const Text('Tìm mùi hương: vani, biển, cà phê...'),
                    onPressed: () => Get.to(() => const SearchScreen()),
                  ),
                ),
                IconButton.outlined(
                  tooltip: 'Quét mã QR',
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed:
                      () => Get.to(
                        () => QRScannerScreen(
                          onScan: (String qr) async {
                            debugPrint('Scanned QR: $qr');
                          },
                        ),
                      ),
                ),
              ],
            ),
          ),
          SizedBox(height: insets.lg),
          // Dùng chung một lần tải cho banner và dải ưu đãi.
          HomeDeals(onOpenStore: _openStore),
          SizedBox(height: insets.lg),
          const AppSectionHeading.shop(title: 'Danh mục'),
          SizedBox(height: insets.sm),
          const TTabViewICategory(isTab1: true),
          SizedBox(height: insets.lg),
          const RepaintBoundary(child: TPromoSlider(isPadding: false)),
          SizedBox(height: insets.lg),
          const StoreCatalog(showCategories: false),
        ],
      ),
    );
  }
}
