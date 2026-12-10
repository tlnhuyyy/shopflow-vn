import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TimeGetController extends GetxController {
  static TimeGetController get instance => Get.find();

  Future<int?> getDeliveryTime() async {
    final supabase = Supabase.instance.client;

    try {
      final response = await supabase
          .from('app_config')
          .select('value')
          .eq('title', 'deliveryInDistrict')
          .maybeSingle();

      if (response == null) return null;

      final valueString = response['value']?.toString() ?? '';
      final deliveryTime = int.tryParse(valueString);
      if (deliveryTime == null || deliveryTime <= 0) return null;
      return deliveryTime;
    } catch (_) {
      return null;
    }
  }
}
