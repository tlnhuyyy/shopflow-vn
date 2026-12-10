import 'package:flutter/material.dart';
import 'package:online_shop/utils/theme/tokens/app_corners.dart';
import 'package:online_shop/utils/theme/tokens/app_insets.dart';
import 'package:online_shop/utils/theme/tokens/app_times.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:online_shop/features/shop/screens/home/widgets/home_categories.dart';

class TTabViewICategory extends StatefulWidget {
  const TTabViewICategory({super.key, this.isTab1 = true});

  final bool isTab1;

  @override
  State<TTabViewICategory> createState() => _TTabViewICategoryState();
}

class _TTabViewICategoryState extends State<TTabViewICategory> {
  late Future<List<Map<String, dynamic>>> _tabsFuture = _loadTabCategories();
  final Map<Object?, Future<List<Map<String, dynamic>>>> _tabContentFutures = {};

  @override
  void didUpdateWidget(covariant TTabViewICategory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isTab1 != widget.isTab1) {
      _tabContentFutures.clear();
      _tabsFuture = _loadTabCategories();
    }
  }

  Future<List<Map<String, dynamic>>> _loadTabCategories() async {
    final response = await Supabase.instance.client
        .from('tab_config')
        .select()
        .eq('is_active', true)
        .eq('tab_location', widget.isTab1 ? 'home' : 'store')
        .order('sort_order', ascending: true);

    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> _loadTabContent(Object? tabId) =>
      _tabContentFutures.putIfAbsent(
        tabId,
        () async => List<Map<String, dynamic>>.from(
          await Supabase.instance.client
              .from('tab_categories')
              .select('tab_id,categories!inner(id,name,image_url)')
              .eq('tab_id', tabId!)
              .order('sort_order'),
        ),
      );

  Widget _buildTabContent(Map<String, dynamic> tabItem) {
    final tabId = tabItem['id'];
    if (tabId == null) return const Center(child: Text('Chưa có danh mục'));
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _loadTabContent(tabId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Center(child: Text('Không thể tải danh mục'));
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text('Chưa có danh mục'));
        }

        final categories = snapshot.data!.map((row) => {
          ...(row['categories'] as Map<String, dynamic>),
          'tab_id': row['tab_id'],
        }).toList();
        return THomeCategories(
          dataList: categories,
          isIcon: tabItem['is_icon'] == true,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insets = AppInsets.of(context);

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _tabsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Center(child: Text('Không thể tải danh mục'));
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(child: Text('Chưa có danh mục'));
        }

        final tabs = snapshot.data!;
        return DefaultTabController(
          length: tabs.length,
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : AppTimes.med,
          child: Column(
            spacing: insets.md,
            children: [
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: colors.onPrimaryContainer,
                unselectedLabelColor: colors.onSurfaceVariant,
                labelStyle: theme.textTheme.labelLarge,
                dividerColor: colors.outlineVariant,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(AppCorners.md),
                ),
                tabs: [
                  for (final tab in tabs)
                    Tab(text: tab['title']?.toString() ?? 'Danh mục'),
                ],
              ),
              SizedBox(
                height: 150,
                child: TabBarView(
                  children: tabs.map(_buildTabContent).toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
