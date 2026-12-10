import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:online_shop/features/admin/admin_shell.dart';
import 'package:online_shop/features/authentication/trang_thai_xac_nhan_email.dart';
import 'package:online_shop/utils/constants/sizes.dart';

/// Địa chỉ nhận phiên sau khi đăng nhập qua trình duyệt.
/// Đồng bộ với AndroidManifest.xml, cấu hình scheme trong Info.plist và Redirect URLs trên Supabase.
const String kDeepLinkDangNhap = 'vn.shopflow.app://login-callback';

class SocialButtons extends StatefulWidget {
  const SocialButtons({super.key});

  @override
  State<SocialButtons> createState() => _SocialButtonsState();
}

class _SocialButtonsState extends State<SocialButtons> with WidgetsBindingObserver {
  /// Dùng chung cờ giữa màn Đăng nhập và Đăng ký để mỗi phiên chỉ điều hướng một lần.
  /// Đặt lại cờ khi đăng xuất để lần đăng nhập sau vẫn điều hướng được.
  static bool _daDieuHuong = false;

  final _client = Supabase.instance.client;

  bool _dangMo = false;
  StreamSubscription<AuthState>? _theoDoiPhien;
  Timer? _moLaiNut;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Widget mới có thể được dựng sau sự kiện `signedOut`, nên đặt lại cờ nếu không còn phiên.
    if (_client.auth.currentSession == null) _daDieuHuong = false;

    // Lệnh OAuth chỉ mở trình duyệt. Phiên về qua liên kết và được phát trên luồng này.
    _theoDoiPhien = _client.auth.onAuthStateChange.listen(
      (data) {
        if (data.event == AuthChangeEvent.signedOut) {
          _daDieuHuong = false;
          return;
        }
        if (data.event != AuthChangeEvent.signedIn) return;
        // Chỉ xử lý lượt OAuth do widget này mở để không điều hướng trùng với đăng nhập bằng mật khẩu.
        if (!_dangMo) return;
        _hoanTat();
      },
      // Lỗi OAuth có thể đến sau khi lệnh mở trình duyệt đã kết thúc, nên bắt lỗi trên luồng này.
      onError: (Object e) {
        if (!mounted || !_dangMo) return;
        setState(() => _dangMo = false);
        _moLaiNut?.cancel();
        _baoLoi(e is AuthException
            ? 'Đăng nhập Google không thành công: ${e.message}'
            : 'Đăng nhập Google không thành công.');
      },
    );
  }

  @override
  void dispose() {
    _moLaiNut?.cancel();
    _theoDoiPhien?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _hoanTat() {
    if (_daDieuHuong) return;
    _daDieuHuong = true;
    _moLaiNut?.cancel();
    if (mounted) setState(() => _dangMo = false);
    // Vẫn điều hướng nếu có hộp thoại che màn hình. Cờ `_daDieuHuong` ngăn gọi lặp.
    Get.offAll(() => const RoleGate());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_dangMo) return;

    // Khi người dùng trở lại app, mở lại nút và tiếp tục chờ vì liên kết đăng nhập có thể về muộn.
    _moLaiNut?.cancel();
    _moLaiNut = Timer(const Duration(seconds: 3), () {
      if (!mounted || !_dangMo) return;
      if (_client.auth.currentSession != null) return;
      setState(() => _dangMo = false);
    });
  }

  void _baoLoi(String thongDiep) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(thongDiep)));
  }

  Future<void> _dangNhapGoogle() async {
    dangChoXacNhanEmail = false;
    if (_dangMo) return;
    setState(() => _dangMo = true);

    try {
      // Google yêu cầu trình duyệt ngoài trên Android. Supabase tự chọn cách mở.
      final daMo = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kDeepLinkDangNhap,
      );
      if (!daMo) {
        if (!mounted) return;
        setState(() => _dangMo = false);
        _baoLoi('Không mở được trình duyệt để đăng nhập Google.');
      }
      // Giữ trạng thái chờ cho đến khi nhận phiên.
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _dangMo = false);
      _baoLoi('Google từ chối: ${e.message}');
    } catch (_) {
      if (!mounted) return;
      setState(() => _dangMo = false);
      _baoLoi('Không kết nối được để đăng nhập Google. Kiểm tra mạng rồi thử lại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _dangMo ? null : _dangNhapGoogle,
      icon: _dangMo
          ? const SizedBox(
              width: TSizes.iconMd,
              height: TSizes.iconMd,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Image(
              width: TSizes.iconMd,
              height: TSizes.iconMd,
              image: AssetImage('assets/icons/google.png'),
            ),
      label: Text(_dangMo ? 'Đang chờ Google…' : 'Tiếp tục với Google'),
    );
  }
}
