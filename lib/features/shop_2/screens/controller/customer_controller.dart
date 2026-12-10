import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/utils/helpers/models/customer_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CustomerController extends GetxController{
  static CustomerController get instance => Get.find();

  final supabase = Supabase.instance.client;

  final user = Rxn<CustomerModel>();

  Future<void> getUserDetail(String id) async {
    final account = supabase.auth.currentUser;
    if (account?.id != id) return;
    try {
      final row = await supabase.from('profiles').select().eq('id', id).maybeSingle();
      if (supabase.auth.currentUser?.id == id) {
        user.value = row == null ? null : CustomerModel.fromJson(row, email: account?.email);
      }
    } catch (error) {
      debugPrint('Could not load profile: $error');
    }
  }
}
