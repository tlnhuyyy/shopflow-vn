
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../utils/theme/custom_themes/shadows.dart';
import '../../../utils/theme/tokens/app_corners.dart';
import '../../../utils/theme/tokens/app_insets.dart';
import 'app_price_text.dart';
import 'app_shimmer_box.dart';

enum AppProductCardLayout { vertical, horizontal }

class AppProductCard extends StatelessWidget {
  const AppProductCard({
    super.key,
    required this.title,
    required this.imageUrl,
    required this.price,
    this.originalPrice,
    this.onTap,
    this.layout = AppProductCardLayout.vertical,
    this.titleOverImage = false,
    this.action,
  });

  final String title;
  final String imageUrl;
  final int price;
  final int? originalPrice;
  final VoidCallback? onTap;
  final AppProductCardLayout layout;
  final bool titleOverImage;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);
    final original = originalPrice;
    final previous =
        original != null && price > 0 && original > price ? original : null;
    const radius = BorderRadius.all(Radius.circular(AppCorners.lg));

    final details = Padding(
      padding: EdgeInsets.all(insets.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!titleOverImage) Text(
            title,
            style: theme.textTheme.titleLarge,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (!titleOverImage) SizedBox(height: insets.xs),
          Wrap(
            spacing: insets.sm,
            runSpacing: insets.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppPriceText(
                price,
                role: previous == null ? AppPriceRole.regular : AppPriceRole.discount,
              ),
              if (previous != null)
                AppPriceText(previous, role: AppPriceRole.previous),
            ],
          ),
        ],
      ),
    );
    final unavailable = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.image_not_supported_outlined, color: colors.onSurfaceVariant),
      ),
    );
    final artwork = imageUrl.trim().isEmpty
        ? unavailable
        : CachedNetworkImage(
            imageUrl: imageUrl.trim(),
            fit: titleOverImage ? BoxFit.contain : BoxFit.cover,
            placeholder: (context, url) =>
                const AppShimmerBox(borderRadius: BorderRadius.zero),
            errorWidget: (context, url, error) => unavailable,
          );

    final image = titleOverImage
        ? Stack(
            fit: StackFit.expand,
            children: [
              artwork,
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xE6121C2B)],
                    stops: [0.25, 1],
                  ),
                ),
              ),
              PositionedDirectional(
                start: insets.sm,
                end: insets.sm,
                bottom: insets.sm,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                ),
              ),
            ],
          )
        : artwork;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [TShadowStyle.product(colors.brightness)],
      ),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (layout == AppProductCardLayout.horizontal) {
                final width = (constraints.maxWidth / 3).clamp(0.0, insets.xxl * 3);
                return Row(
                  children: [
                    SizedBox.square(dimension: width.toDouble(), child: image),
                    Expanded(child: details),
                    if (action != null) action!,
                  ],
                );
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (constraints.hasBoundedHeight)
                    Expanded(child: image)
                  else
                    AspectRatio(aspectRatio: 1, child: image),
                  if (action == null)
                    details
                  else
                    Row(
                      children: [
                        Expanded(child: details),
                        action!,
                      ],
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
