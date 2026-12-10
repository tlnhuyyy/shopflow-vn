import 'package:flutter/material.dart';
import 'package:online_shop/utils/constants/colors.dart';
import 'package:online_shop/utils/constants/image_strings.dart';
import 'package:online_shop/utils/constants/sizes.dart';

class TRoundedImage extends StatelessWidget {
  const TRoundedImage({
    super.key,
    this.width,
    this.height,
    required this.imageUrl,
    this.applyImageRadius = false,
    this.border,
    this.backgroundColor = TColors.light,
    this.fit = BoxFit.contain,
    this.padding,
    this.isNetworkImage = false,
    this.onPressed,
    this.borderRadius = TSizes.md,
  });

  final double? width, height;
  final String imageUrl;
  final bool applyImageRadius;
  final BoxBorder? border;
  final Color backgroundColor;
  final BoxFit? fit;
  final EdgeInsetsGeometry? padding;
  final bool isNetworkImage;
  final VoidCallback? onPressed;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final trimmed = imageUrl.trim();
    final fallback = Icon(
      Icons.image_outlined,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );

    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: width,
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          border: border,
          color: backgroundColor,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: ClipRRect(
          borderRadius:
              applyImageRadius
                  ? BorderRadius.circular(borderRadius)
                  : BorderRadius.zero,
          child:
              trimmed.isEmpty
                  ? Center(child: fallback)
                  : FadeInImage(
                    // Dùng `fit` của nơi gọi để banner có thể phủ kín khung, còn ảnh sản phẩm vẫn giữ trọn hình.
                    fit: fit ?? BoxFit.contain,
                    image:
                        isNetworkImage
                            ? NetworkImage(trimmed)
                            : AssetImage(trimmed) as ImageProvider,
                    placeholder: const AssetImage(TImages.placeholder_image),
                    imageErrorBuilder:
                        (context, error, stackTrace) => Center(child: fallback),
                  ),
        ),
      ),
    );
  }
}
