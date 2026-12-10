import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/features/admin/admin_shell.dart';
import 'package:online_shop/features/authentication/trang_thai_xac_nhan_email.dart';
import 'package:online_shop/features/authentication/screens/login/password_recovery.dart';
import 'package:online_shop/features/shop/screens/home/controllers/home_controllers.dart';
import 'package:online_shop/features/shop_2/screens/controller/customer_controller.dart';
import 'package:online_shop/features/splash_screen/splash_screen.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/theme/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final controller = Get.put(HomeControllers());
  late final StreamSubscription<AuthState> _authSubscription;
  bool _recoveryOpen = false;

  @override
  void initState() {
    super.initState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.signedOut) {
          dangChoXacNhanEmail = false;
          if (Get.isRegistered<HomeControllers>()) {
            HomeControllers.instance.user.value = null;
          }
          if (Get.isRegistered<CustomerController>()) {
            CustomerController.instance.user.value = null;
          }
          return;
        }
        if (state.event == AuthChangeEvent.signedIn && dangChoXacNhanEmail) {
          dangChoXacNhanEmail = false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            Get.offAll(() => const RoleGate());
            Get.snackbar('Xác nhận email', 'Tài khoản đã được xác nhận.');
          });
          WidgetsBinding.instance.ensureVisualUpdate();
          return;
        }
        if (state.event != AuthChangeEvent.passwordRecovery || _recoveryOpen) {
          return;
        }
        _recoveryOpen = true;
        // Đợi bộ điều hướng sẵn sàng vì liên kết có thể mở app từ trạng thái tắt.
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          try {
            await Get.offAll<void>(() => const PasswordRecoveryScreen(setPassword: true));
          } finally {
            _recoveryOpen = false;
          }
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      },
      // Bắt lỗi liên kết xác nhận hết hạn hoặc đã dùng để hướng dẫn người dùng xin liên kết mới.
      onError: (Object loi) {
        if (!dangChoXacNhanEmail || loi is! AuthException) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Get.snackbar(
            'Xác nhận email',
            'Link xác nhận không dùng được (có thể đã hết hạn). '
                'Hãy đăng nhập lại hoặc đăng ký để nhận link mới.',
          );
        });
      },
    );
    controller.loadThemeMode();
    // Tải màu sau khi đăng ký lắng nghe vì mạng chậm có thể trì hoãn lúc mở app.
    final initialColor = TColors.primary;
    unawaited(TColors.loadPrimaryColorFromSupabase().then((_) {
      if (mounted && TColors.primary != initialColor) setState(() {});
    }));
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => GetMaterialApp(
        debugShowCheckedModeBanner: false,
        themeMode: controller.themeMode.value,
        theme: TAppTheme.lightTheme,
        darkTheme: TAppTheme.darkTheme,
        home: const SplashScreen(),
      ),
    );
  }
}

class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({super.key});

  @override
  // Cho thông báo xuống dòng để hướng dẫn thêm `--dart-define` đọc được trên màn hình nhỏ.
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Icon(Icons.settings_ethernet, size: 56),
                const SizedBox(height: 20),
                const Text(
                  'Chưa cấu hình Supabase',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                const Text(
                  'App cần địa chỉ project và khoá anon của Supabase thì mới chạy được. '
                  'Hai giá trị này KHÔNG được ghi trong mã nguồn; phải truyền lúc build.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, height: 1.4),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const SelectableText(
                    'flutter run \\\n'
                    '  --dart-define=SUPABASE_URL=https://<id>.supabase.co \\\n'
                    '  --dart-define=SUPABASE_ANON_KEY=<anon key>',
                    style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.5),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Xem docs/SETUP_VI.md mục 3 và mục 5.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
