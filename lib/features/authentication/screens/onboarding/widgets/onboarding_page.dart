import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/helpers/helper_function.dart';

class OnBoardingPage extends StatelessWidget {
  const OnBoardingPage({
    super.key,
    required this.image,
    required this.title,
    required this.subTitle,
    required this.headTitle, this.isRight = false,
  });

  final String image, title, subTitle, headTitle;
  final bool isRight;

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunction.isDarkMode(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 120),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: isRight ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: screenWidth * 0.8,
                constraints: BoxConstraints(minHeight: screenHeight * 0.30),
                decoration: BoxDecoration(
                  color: TColors.primary,
                  borderRadius: isRight
                      ? const BorderRadius.only(bottomLeft: Radius.circular(350))
                      : const BorderRadius.only(bottomRight: Radius.circular(350)),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: TSizes.lg, vertical: TSizes.sm),
                    child: Column(
                      crossAxisAlignment: isRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        Image(
                          image: AssetImage(
                            dark ? TImages.appDarkLogo : TImages.appLightLogo,
                          ),
                          width: 88,
                          height: 88,
                        ),
                        Text(
                          headTitle,
                          textAlign: isRight ? TextAlign.end : TextAlign.start,
                          style: Theme.of(context).textTheme.headlineMedium!.apply(color: Colors.white),
                        ),
                        const SizedBox(height: TSizes.xs),
                        Text(
                          'Đồng hành cùng bạn trong từng đơn hàng',
                          textAlign: isRight ? TextAlign.end : TextAlign.start,
                          style: Theme.of(context).textTheme.titleMedium!.apply(
                            color: Colors.white.withOpacity(0.9),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Lottie.asset(
            image,
            width: screenWidth * 0.8,
            height: screenHeight * 0.36,
            errorBuilder:
                (context, error, stackTrace) =>
                    const Text("Không thể tải hình ảnh"),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: TSizes.defaultSpace),
            child: Column(
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Text(
                  subTitle,
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
