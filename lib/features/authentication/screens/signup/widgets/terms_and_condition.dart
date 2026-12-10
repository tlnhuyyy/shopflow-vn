import 'package:flutter/material.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/constants/colors.dart';

/// Màn đăng ký giữ trạng thái để kiểm tra trước khi gọi `signUp`.
class TermsAndCondition extends StatelessWidget {
  const TermsAndCondition({
    super.key,
    required this.dark,
    required this.value,
    required this.onChanged,
  });

  final bool dark;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: TSizes.lg,
          height: TSizes.lg,
          child: Checkbox(
            value: value,
            onChanged: (chon) => onChanged(chon ?? false),
          ),
        ),
        const SizedBox(width: TSizes.sm),
        Expanded(
          child: GestureDetector(
            onTap: () => onChanged(!value),
            child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Tôi đồng ý với ',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                TextSpan(
                  text: 'Chính sách bảo mật',
                  style: Theme.of(context).textTheme.bodyMedium!.apply(
                    color: dark ? TColors.textWhite : Colors.blue,
                    decoration: TextDecoration.underline,
                    decorationColor: dark ? TColors.textWhite : Colors.blue,
                  ),
                ),
                TextSpan(
                  text: ' và ',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                TextSpan(
                  text: 'Điều khoản sử dụng',
                  style: Theme.of(context).textTheme.bodyMedium!.apply(
                    color: dark ? TColors.textWhite : Colors.blue,
                    decoration: TextDecoration.underline,
                    decorationColor: dark ? TColors.textWhite : Colors.blue,
                  ),
                ),
              ],
            ),
            ),
          ),
        ),
      ],
    );
  }
}
