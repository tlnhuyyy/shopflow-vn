import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:online_shop/common/widgets/app/app_shop_card.dart';
import 'package:online_shop/utils/repository/product_model/brand_model.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:online_shop/utils/repository/product_model/variation_model.dart';
import 'package:online_shop/utils/theme/app_theme.dart';

ProductModel _sp({int stock = 5, int? sale}) => ProductModel(
      id: 'p1',
      title: 'Áo sơ mi linen trắng tay dài dáng rộng cho mùa hè',
      brand: BrandModel(title: 'ShopFlow', category: 'ao', isFeatured: false, imageUrl: ''),
      stock: stock,
      price: 450000,
      salesPrice: sale,
      thumbnail: '',
      rating: 4.6,
      ratingCount: 12,
    );

/// Dựng dải như Trang chủ, dùng chiều cao từ AppShopStrip và bề rộng `cardWidth`.
Widget _dai(ProductModel p, double scale) => MaterialApp(
      theme: TAppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(size: const Size(412, 915), textScaler: TextScaler.linear(scale)),
        child: Scaffold(
          body: Builder(
            builder: (context) => SizedBox(
              height: AppShopStrip.height(context),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [SizedBox(width: AppShopStrip.cardWidth, child: AppShopCard(product: p))],
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('thẻ giảm giá không tràn ở cỡ chữ $scale', (tester) async {
      await tester.pumpWidget(_dai(_sp(sale: 315000), scale));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('-30%'), findsOneWidget);
    });
  }

  test('14,5% làm tròn số nguyên thành 15%', () {
    final p = ProductModel(id: 'a', price: 200000, salesPrice: 171000, stock: 3);
    expect(ShopPrice.of(p).percent, 15);
  });

  test('giá sale 0 không thành -100%', () {
    final p = ProductModel(id: 'b', price: 200000, salesPrice: 0, stock: 3);
    final d = ShopPrice.of(p);
    expect(d.hasDiscount, isFalse);
    expect(d.price, 200000);
  });

  test('giảm ở sản phẩm cha, biến thể chỉ có giá thanh toán (seed AO-001)', () {
    final p = ProductModel(
      id: 'c',
      price: 250000,
      salesPrice: 199000,
      variation: [
        ProductVariantionsModel(id: 'v1', price: 199000, stock: 0, attributesValues: const {}, isDefault: true),
        ProductVariantionsModel(id: 'v2', price: 199000, stock: 4, attributesValues: const {}),
      ],
    );
    final d = ShopPrice.of(p);
    expect(d.variation?.id, 'v2', reason: 'bỏ qua biến thể mặc định đã hết hàng');
    expect(d.original, 250000);
    expect(d.price, 199000);
    expect(d.percent, 20);
  });

  testWidgets('lưới 2 cột màn 320dp, chữ 200% không tràn', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _sp(sale: 315000);
    await tester.pumpWidget(MaterialApp(
      theme: TAppTheme.lightTheme,
      home: MediaQuery(
        data: const MediaQueryData(size: Size(320, 900), textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: LayoutBuilder(builder: (context, box) {
            final cell = (box.maxWidth - 12) / 2;
            return GridView.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisExtent: AppShopStrip.heightFor(context, cell),
              ),
              itemCount: 2,
              itemBuilder: (_, __) => AppShopCard(product: p),
            );
          }),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('hết hàng: có nhãn và nút thêm giỏ bị khoá', (tester) async {
    await tester.pumpWidget(_dai(_sp(stock: 0), 1.0));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Hết hàng'), findsOneWidget);
    final nut = tester.widget<IconButton>(find.byType(IconButton));
    expect(nut.onPressed, isNull);
  });
}
