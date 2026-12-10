import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class QrCodeController extends GetxController{
  static QrCodeController get instance => Get.find();
  final supabase = Supabase.instance.client;

Future<Map<String, dynamic>?> fetchProductByQRCode(String qrCode) async {
  final userId = supabase.auth.currentUser?.id;
  if (userId == null) return null;
  final response = await supabase
      .from('orders')
      .select('*,order_items(*)')
      .eq('order_code', qrCode)
      .eq('user_id', userId)
      .maybeSingle();

  if (response == null) {
    print('No product found with QR: $qrCode');
    return null;
  }

  return response as Map<String, dynamic>?;
}


}