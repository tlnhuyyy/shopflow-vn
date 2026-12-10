import 'package:online_shop/common/widgets/app/app_price_text.dart';
import 'package:flutter/material.dart';
import 'package:online_shop/utils/constants/sizes.dart';
import 'package:online_shop/utils/repository/product_model/variation_model.dart';
import 'package:collection/collection.dart';

class ProductVariationSelector extends StatefulWidget {
  final List<dynamic> productAttributes;
  final List<ProductVariantionsModel> variations;
  final Function(ProductVariantionsModel?)? onVariationSelected;
  final bool selectDefault;

  const ProductVariationSelector({
    super.key,
    required this.productAttributes,
    required this.variations,
    this.onVariationSelected,
    this.selectDefault = true,
  });

  @override
  State<ProductVariationSelector> createState() =>
      _ProductVariationSelectorState();
}

class _ProductVariationSelectorState extends State<ProductVariationSelector> {
  Map<String, String> selectedAttributes = {};
  ProductVariantionsModel? selectedVariation;

  @override
  void initState() {
    super.initState();

    if (!widget.selectDefault) return;
    final initial =
        widget.variations.firstWhereOrNull(
          (variant) => variant.isDefault == true,
        ) ??
        widget.variations.firstOrNull;
    if (initial == null) return;
    selectedAttributes = {...initial.attributesValues};
    selectedVariation = initial;
    widget.onVariationSelected?.call(initial);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.selectDefault && selectedVariation == null)
          const Text('Chọn phân loại để thêm vào giỏ hàng.'),
        if (!widget.selectDefault && widget.productAttributes.isEmpty)
          Wrap(
            spacing: TSizes.sm,
            children: [
              for (final variation in widget.variations)
                ChoiceChip(
                  label: Text(variation.sku.isEmpty
                      ? 'Phân loại ${variation.id}'
                      : variation.sku),
                  selected: selectedVariation?.id == variation.id,
                  onSelected: (selected) {
                    if (!selected) return;
                    setState(() => selectedVariation = variation);
                    widget.onVariationSelected?.call(variation);
                  },
                ),
            ],
          ),
        ...widget.productAttributes.map((attribute) {
          final attrName = attribute.name ?? '';
          final List<String> values = attribute.values ?? [];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(attrName, style: Theme.of(context).textTheme.titleMedium),
              Wrap(
                spacing: TSizes.sm,
                children:
                    values.map((value) {
                      final isSelected = selectedAttributes[attrName] == value;
                      return ChoiceChip(
                        label: Text(value),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() {
                              selectedAttributes[attrName] = value;
                              _matchVariation();
                            });
                          }
                        },
                      );
                    }).toList(),
              ),
              const SizedBox(height: TSizes.md),
            ],
          );
        }),

        const Divider(height: TSizes.lg),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (selectedVariation != null) ...[
                    if (selectedVariation!.effectivePrice <
                        selectedVariation!.price)
                      AppPriceText(
                        selectedVariation!.price,
                        role: AppPriceRole.previous,
                      ),
                    AppPriceText(selectedVariation!.effectivePrice),
                    Text(
                      selectedVariation!.stock != 0
                          ? '🟢 Còn ${selectedVariation!.stock} sản phẩm'
                          : '🔴 Hết hàng',
                    ),
                    if (selectedVariation!.description.trim().isNotEmpty) ...[
                      const SizedBox(height: TSizes.xs),
                      const Text('Mô tả:'),
                      Text(
                        selectedVariation!.description,
                        softWrap: true,
                        overflow: TextOverflow.visible,
                      ),
                    ],
                  ] else if (widget.productAttributes.isNotEmpty &&
                      selectedAttributes.length == widget.productAttributes.length)
                    const Text(
                      'Không có phân loại phù hợp',
                      style: TextStyle(color: Colors.red),
                    ),
                ],
              ),
            ),

            const SizedBox(width: TSizes.sm),

            if (selectedVariation != null &&
                selectedVariation!.image.value.isNotEmpty)
              Image.network(
                selectedVariation!.image.value,
                height: 120,
                width: 120,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
          ],
        ),
      ],
    );
  }

  void _matchVariation() {
    final match = widget.variations.firstWhereOrNull((variation) {
      return const MapEquality().equals(
        variation.attributesValues,
        selectedAttributes,
      );
    });

    setState(() {
      selectedVariation = match;
    });

    widget.onVariationSelected?.call(selectedVariation);
  }
}
