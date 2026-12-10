
import 'package:flutter/material.dart';

enum AppOrderStatus {
  pendingPayment('pending_payment', 'Chờ thanh toán'),
  confirmed('confirmed', 'Đã xác nhận'),
  packing('packing', 'Đang đóng gói'),
  shipping('shipping', 'Đang giao'),
  delivered('delivered', 'Đã giao'),
  completed('completed', 'Hoàn tất'),
  cancelled('cancelled', 'Đã hủy'),

  /// Khách đã trả tiền nhưng kho hết hàng. Nếu cần hoàn tiền, quản trị viên xử lý trên cổng VNPay.
  paidOutOfStock('paid_out_of_stock', 'Đã trả tiền — hết hàng');

  const AppOrderStatus(this.code, this.label);

  final String code;
  final String label;

  static AppOrderStatus? fromCode(String code) {
    for (final status in values) {
      if (status.code == code) return status;
    }
    return null;
  }
}

typedef AppColorPair = ({Color background, Color foreground});

class AppPalette {
  AppPalette._();

  static const lightProductShadow = Color(0x1A1A2633);
  static const darkProductShadow = Color(0x66000000);

  static ColorScheme scheme(Color seed, Brightness brightness) =>
      ColorScheme.fromSeed(seedColor: seed, brightness: brightness);

  static Color price(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xFF85E2C5)
      : const Color(0xFF00624F);

  static Color discount(Brightness brightness) => brightness == Brightness.dark
      ? const Color(0xFFFFB4A9)
      : const Color(0xFF9C3027);

  static AppColorPair status(AppOrderStatus status, Brightness brightness) {
    final (lightBackground, lightForeground, darkBackground, darkForeground) =
        switch (status) {
      AppOrderStatus.pendingPayment => (0xFFFFE9B6, 0xFF6C4500, 0xFF4F3200, 0xFFFFDB8B),
      AppOrderStatus.confirmed => (0xFFDBEAFF, 0xFF11477B, 0xFF10365A, 0xFFACD3FF),
      AppOrderStatus.packing => (0xFFEDE1FF, 0xFF54297E, 0xFF40235B, 0xFFE7C7FF),
      AppOrderStatus.shipping => (0xFFCEF3FF, 0xFF005266, 0xFF003D4C, 0xFF93E6FB),
      AppOrderStatus.delivered => (0xFFD5F6E8, 0xFF005740, 0xFF003F31, 0xFF8FE4C3),
      AppOrderStatus.completed => (0xFFE4F3CC, 0xFF355514, 0xFF293E12, 0xFFC1E68D),
      AppOrderStatus.cancelled => (0xFFFFE0DC, 0xFF8B241B, 0xFF652019, 0xFFFFB4A9),
      // Màu cam đậm làm nổi đơn hết hàng cần xử lý.
      AppOrderStatus.paidOutOfStock => (0xFFFFDCC2, 0xFF8A3E00, 0xFF632C00, 0xFFFFB77C),
    };
    final dark = brightness == Brightness.dark;
    return (
      background: Color(dark ? darkBackground : lightBackground),
      foreground: Color(dark ? darkForeground : lightForeground),
    );
  }
}
