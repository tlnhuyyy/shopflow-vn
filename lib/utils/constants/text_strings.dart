class TText {
  static String authErrorMessage(String message) {
    final error = message.toLowerCase();
    if (error.contains('invalid login credentials')) {
      return 'Email hoặc mật khẩu chưa đúng. Vui lòng kiểm tra lại.';
    }
    if (error.contains('email not confirmed')) {
      return 'Hãy xác nhận email trước khi đăng nhập.';
    }
    if (error.contains('already registered')) {
      return 'Email này đã được đăng ký. Bạn có thể đăng nhập bằng tài khoản hiện có.';
    }
    if (error.contains('rate limit') ||
        error.contains('too many requests') ||
        error.contains('only request this after')) {
      return 'Bạn đã thử quá nhiều lần. Vui lòng đợi một lát rồi thử lại.';
    }
    if (error.contains('different from the old password') ||
        error.contains('same password')) {
      return 'Mật khẩu mới phải khác mật khẩu hiện tại.';
    }
    if (error.contains('password')) {
      return 'Mật khẩu chưa đáp ứng yêu cầu. Hãy chọn mật khẩu mạnh hơn.';
    }
    if (error.contains('email')) {
      return 'Vui lòng kiểm tra địa chỉ email rồi thử lại.';
    }
    return 'Không thể xác thực tài khoản. Vui lòng kiểm tra kết nối và thử lại.';
  }

  // Ứng dụng
  static const String appName = 'ShopFlow VN';

  // Hướng dẫn lần đầu

  static const String onBoardScreenHead1 = 'Chào mừng đến với $appName';
  static const String onBoardScreenHead1SubTitile = 'Chọn sản phẩm yêu thích';
  static const String onBoardingScreen1Body =
      'Khám phá sản phẩm phù hợp với bạn và tận hưởng niềm vui mua sắm!';

  static const String onBoardScreenHead2 = 'Thanh toán an toàn';
  static const String onBoardScreenHead2SubTitile =
      'Thanh toán nhanh chóng, thuận tiện';
  static const String onBoardingScreen2Body =
      'Đặt hàng dễ dàng với phương thức thanh toán an toàn, phù hợp với bạn.';

  static const String onBoardScreenHead3 = 'Giao hàng tận nơi';
  static const String onBoardScreenHead3SubTitile = 'Theo dõi đơn hàng';
  static const String onBoardingScreen3Body =
      'Nhận hàng nhanh chóng và theo dõi từng bước giao hàng.';

  static const String second_screen_text = 'Cửa hàng';

  static const String third_screen_text = "Yêu thích";
}
