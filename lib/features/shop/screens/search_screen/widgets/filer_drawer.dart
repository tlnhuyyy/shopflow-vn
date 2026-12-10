import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:online_shop/common/widgets/app/app_button.dart';
import 'package:online_shop/common/widgets/app/app_section_heading.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';

import '../controller/search_controller.dart';

class FilterDrawer extends StatefulWidget {
  const FilterDrawer({super.key, required this.controller});

  final ProductSearchController controller;

  @override
  State<FilterDrawer> createState() => _FilterDrawerState();
}

class _FilterDrawerState extends State<FilterDrawer> {
  late String _category;
  late String _brand;

  @override
  void initState() {
    super.initState();
    _category = widget.controller.selectedCategory.value;
    _brand = widget.controller.selectedBrand.value;
    widget.controller.fetchCategories();
    widget.controller.fetchBrands();
  }

  @override
  Widget build(BuildContext context) {
    final insets = AppInsets.of(context);
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(insets.lg),
          children: [
            const AppSectionHeading(title: 'Bộ lọc'),
            SizedBox(height: insets.lg),
            Obx(() => _select(
              label: 'Danh mục',
              selected: _category,
              options: widget.controller.categories,
              onChanged: (value) => setState(() => _category = value),
            )),
            SizedBox(height: insets.md),
            Obx(() => _select(
              label: 'Thương hiệu',
              selected: _brand,
              options: widget.controller.brands,
              onChanged: (value) => setState(() => _brand = value),
            )),
            SizedBox(height: insets.lg),
            AppButton(
              label: 'Áp dụng bộ lọc',
              onPressed: () {
                widget.controller.updateFilters(category: _category, brand: _brand);
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _select({
    required String label,
    required String selected,
    required Iterable<String> options,
    required ValueChanged<String> onChanged,
  }) {
    final available = {'', ...options, selected};
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected,
          isExpanded: true,
          items: [
            for (final option in available)
              DropdownMenuItem(
                value: option,
                child: Text(option.isEmpty ? 'Tất cả' : option,
                  overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) {
            if (value != null) onChanged(value);
          },
        ),
      ),
    );
  }
}
