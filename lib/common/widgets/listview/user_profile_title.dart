import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:online_shop/features/authentication/screens/login/login.dart';
import 'package:online_shop/features/personailization/screens/profile/profile.dart';
import 'package:online_shop/features/shop_2/screens/controller/customer_controller.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TUserProfileTitle extends StatelessWidget {
  const TUserProfileTitle({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = CustomerController.instance;
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) => Obx(() {
        final account = auth.currentUser;
        final profile = controller.user.value;
        final current = account != null && profile?.customerID == account.id ? profile : null;
        final avatar = current?.customerImage;
        final hasAvatar = avatar != null && avatar.isNotEmpty;
        final ImageProvider image = hasAvatar
            ? NetworkImage(avatar)
            : const AssetImage(TImages.appLightLogo);
        final rawName = current?.customerName?.trim();
        final displayName =
            rawName != null && rawName.isNotEmpty
                ? rawName
                : (account == null ? 'Khách' : 'Tài khoản');
        return ListTile(
          leading: CircleAvatar(
            radius: 25,
            backgroundImage: image,
            onBackgroundImageError: hasAvatar ? (_, __) {} : null,
          ),
          title: Text(displayName,
              style: Theme.of(context).textTheme.headlineSmall?.apply(color: Colors.white)),
          subtitle: account?.email == null ? null : Text(account!.email!,
              style: Theme.of(context).textTheme.bodyMedium?.apply(color: Colors.white)),
          trailing: account == null
              ? TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () => Get.to(() => const LoginScreen()),
                  child: const Text('Đăng nhập'),
                )
              : current == null ? null : IconButton(
                  onPressed: () async {
                    await Get.to(() => ProfileScreen(customerModel: current));
                    if (auth.currentUser?.id == account.id) await controller.getUserDetail(account.id);
                  },
                  icon: const Icon(Iconsax.edit_copy, color: Colors.white),
                ),
        );
      }),
    );
  }
}
