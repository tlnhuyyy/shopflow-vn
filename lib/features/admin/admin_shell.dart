import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:online_shop/features/admin/admin_accounts.dart';
import 'package:online_shop/features/admin/admin_coupons.dart';
import 'package:online_shop/features/admin/admin_dashboard.dart';
import 'package:online_shop/features/shop/screens/orders/admin_orders.dart';
import 'package:online_shop/features/shop/screens/settings/settings.dart';
import 'package:online_shop/navigation_menu.dart';

/// Các RPC quản trị như `advance_order_status` tự kiểm `is_admin()`.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _tab = 0;

  static const _manHinh = <Widget>[
    AdminDashboardScreen(),
    AdminOrdersScreen(),
    AdminAccountsScreen(),
    AdminCouponsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final mau = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(
        children: [
          Material(
            color: mau.primary,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.admin_panel_settings,
                      color: mau.onPrimary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Chế độ quản trị',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: mau.onPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => Get.to(() => NavigationMenu()),
                      icon: Icon(
                        Icons.storefront_outlined,
                        size: 18,
                        color: mau.onPrimary,
                      ),
                      label: Text(
                        'Xem như khách',
                        style: TextStyle(color: mau.onPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: _manHinh[_tab],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.insert_chart_outlined),
            selectedIcon: Icon(Icons.insert_chart),
            label: 'Tổng quan',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Đơn hàng',
          ),
          NavigationDestination(
            icon: Icon(Icons.group_outlined),
            selectedIcon: Icon(Icons.group),
            label: 'Khách hàng',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_offer_outlined),
            selectedIcon: Icon(Icons.local_offer),
            label: 'Mã giảm giá',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Tài khoản',
          ),
        ],
      ),
    );
  }
}

/// Dùng chung sau đăng nhập, đăng ký và màn chờ. Nếu không đọc được vai trò thì vào giao diện khách.
class RoleGate extends StatefulWidget {
  const RoleGate({super.key});

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  final _client = Supabase.instance.client;

  /// Giữ Future trong State để không tải lại vai trò và mất tab đang mở mỗi lần dựng widget.
  late Future<bool> _laQuanTri = canManageOrders(_client);

  /// Chỉ tải lại vai trò khi UID đổi để dữ liệu tài khoản cũ không còn hiện và lần làm mới token không làm mất tab.
  String? _uid = Supabase.instance.client.auth.currentUser?.id;

  late final StreamSubscription<AuthState> _theoDoiPhien = _client
      .auth
      .onAuthStateChange
      .listen((state) {
        final uidMoi = state.session?.user.id;
        if (uidMoi == _uid) return;
        _uid = uidMoi;
        if (mounted) setState(() => _laQuanTri = canManageOrders(_client));
      });

  @override
  void initState() {
    super.initState();
    _theoDoiPhien; // Khởi tạo trường `late` để bắt đầu theo dõi phiên.
  }

  @override
  void dispose() {
    _theoDoiPhien.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _laQuanTri,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.data == true ? const AdminShell() : NavigationMenu();
      },
    );
  }
}
