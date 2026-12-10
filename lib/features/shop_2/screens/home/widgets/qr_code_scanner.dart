import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:online_shop/features/authentication/screens/product_review_screen/product_review_screen.dart';
import 'package:online_shop/features/shop_2/screens/controller/qr_code_controller.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';

class QRScannerScreen extends StatefulWidget {
  final Function(String) onScan;

  const QRScannerScreen({super.key, required this.onScan});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

class _QRScannerScreenState extends State<QRScannerScreen> {
  final QrCodeController qrCodeController = Get.put(QrCodeController());
  final MobileScannerController cameraController = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
    returnImage: false,
    detectionTimeoutMs: 250,
  );

  bool _scanned = false;
  bool _navigated = false;

  @override
  void dispose() {
    cameraController.dispose();
    super.dispose();
  }

  Future<void> _handleBarcode(BarcodeCapture capture) async {
    if (_scanned || _navigated || capture.barcodes.isEmpty) return;
    final code = capture.barcodes.first.rawValue?.trim();
    if (code == null || code.isEmpty) return;
    _scanned = true;
    try {
      final row = await qrCodeController.fetchProductByQRCode(code);
      if (!mounted) return;
      if (row == null) {
        Get.snackbar('Mã QR', 'Không tìm thấy đơn hàng của bạn.');
        return;
      }
      _navigated = true;
      unawaited(cameraController.stop());
      widget.onScan(code);
      if (!mounted) return;
      Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute(
        builder: (_) => ProductReviewScreen(orderModel: OrderModel.fromJson(row)),
      ));
    } catch (_) {
      if (mounted) {
        Get.snackbar('Mã QR', 'Không thể tải đơn hàng. Vui lòng thử lại.');
      }
    } finally {
      if (!_navigated) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (mounted) _scanned = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quét mã QR')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(TSizes.defaultSpace),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Quét mã QR để đánh giá sản phẩm',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: TSizes.spaceBetwwenSections),
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outline,
                        width: 1,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: MobileScanner(
                      controller: cameraController,
                      onDetect: _handleBarcode,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
