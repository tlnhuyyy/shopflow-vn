import 'package:flutter/material.dart';
import 'package:online_shop/features/authentication/controllers/onboarding_controller.dart';
import 'package:online_shop/utils/constants/sizes.dart';


class OnBoardSkip extends StatelessWidget {
  const OnBoardSkip({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      right: TSizes.defaultSpace,
      child: SafeArea(
        bottom: false,
        child: TextButton(
          onPressed: () => OnBoardingController.instance.skipPage(),
          child: const Text('Bỏ qua'),
        ),
      ),
    );
  }
}
