import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/section_heading.dart';
import 'package:online_shop/common/widgets/custom_shapes/containers/tags/t_discount_tag.dart';
import 'package:online_shop/features/authentication/screens/onboarding/widgets/onboaring_skip.dart';
import 'package:online_shop/features/authentication/screens/onboarding/widgets/onboarding_page.dart';
import 'package:online_shop/features/shop/screens/cart/controller/cart_item_model.dart';
import 'package:online_shop/features/shop/screens/cart/widgets/cart_line.dart';
import 'package:online_shop/utils/constants/text_strings.dart';
import 'package:online_shop/utils/helpers/models/address_model.dart';
import 'package:online_shop/utils/helpers/models/order_model.dart';
import 'package:online_shop/utils/repository/product_model/attributes_model.dart';
import 'package:online_shop/utils/repository/product_model/product_model.dart';
import 'package:online_shop/utils/repository/product_model/variation_model.dart';
import 'package:online_shop/utils/theme/app_theme.dart';

void main() {
  testWidgets(
    'OnBoardingPage va OnBoardSkip trong Stack khong loi ParentDataWidget hay overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                OnBoardingPage(
                  image: 'assets/animations/missing.json',
                  title: TText.onBoardScreenHead1SubTitile,
                  subTitle: TText.onBoardingScreen1Body,
                  headTitle: TText.onBoardScreenHead1,
                  isRight: true,
                ),
                OnBoardSkip(),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Bỏ qua'), findsOneWidget);
      expect(find.text(TText.onBoardScreenHead1), findsOneWidget);
    },
  );

  test('OrderModel._addresses giu ward_name cho dia chi 2 cap VN va AddressModel chiu null', () {
    final order = OrderModel.fromJson({
      'id': 1,
      'order_code': 'SF-001',
      'shipping_address': {
        'id': null,
        'receiver_name': 'Nguyen Van A',
        'phone': null,
        'street': null,
        'district_name': '',
        'ward_name': 'Phường Bến Nghé',
        'province_name': 'TP. Hồ Chí Minh',
      },
      'order_items': <Map<String, dynamic>>[],
    });

    expect(order.shippingAddress, hasLength(1));
    final addr = order.shippingAddress.first;
    expect(addr.id, '');
    expect(addr.phone, '');
    expect(addr.street, '');
    expect(addr.wardName, 'Phường Bến Nghé');
    expect(addr.state, 'TP. Hồ Chí Minh');

    final roundTrip = AddressModel.fromJson(addr.toJson());
    expect(roundTrip.wardName, 'Phường Bến Nghé');
  });

  test('ProductModel giu scent va brand null khi toJson/fromJson, bien the doc label', () {
    final original = ProductModel(
      id: '10',
      title: 'Mykonos California Blue',
      price: 750000,
      salesPrice: 650000,
      scent: {'nong_do': 'EDP', 'nhom_huong': 'Biển'},
      variation: [
        ProductVariantionsModel.fromJson({
          'id': 5,
          'label': '50ml',
          'price_vnd': 540000,
          'stock': 3,
          'is_default': true,
          'attributes': {'Dung tích': '50ml'},
        }),
      ],
    );

    final json = original.toJson();
    expect(json['brand'], isNull);
    expect(json['scent'], {'nong_do': 'EDP', 'nhom_huong': 'Biển'});

    final restored = ProductModel.fromJson(json);
    expect(restored.brand, isNull);
    expect(restored.scent, {'nong_do': 'EDP', 'nhom_huong': 'Biển'});
    expect(restored.variation?.first.sku, '50ml');
    expect(restored.variation?.first.isDefault, isTrue);
    expect(restored.productAttributes, hasLength(1));

    final attr = ProductAttributeModel.fromJson({'Name': null, 'Values': null});
    expect(attr.name, '');
    expect(attr.values, isEmpty);
  });

  test('CartItem.purchasable kiem ca available va stock > 0', () {
    final availableItem = CartItem(
      id: '1',
      title: 'A',
      image: '',
      quantity: 1,
      price: 100000,
      stock: 2,
      available: true,
      variationAttributes: const {},
    );
    final outOfStock = CartItem(
      id: '2',
      title: 'B',
      image: '',
      quantity: 1,
      price: 100000,
      stock: 0,
      available: true,
      variationAttributes: const {},
    );
    final inactive = CartItem(
      id: '3',
      title: 'C',
      image: '',
      quantity: 1,
      price: 100000,
      stock: 5,
      available: false,
      variationAttributes: const {},
    );

    expect(availableItem.purchasable, isTrue);
    expect(outOfStock.purchasable, isFalse);
    expect(inactive.purchasable, isFalse);
  });

  test('TText.authErrorMessage dich loi trung mat khau cu va rate limit sang tieng Viet', () {
    expect(
      TText.authErrorMessage('New password should be different from the old password.'),
      'Mật khẩu mới phải khác mật khẩu hiện tại.',
    );
    expect(
      TText.authErrorMessage('For security purposes, you can only request this after 59 seconds.'),
      'Bạn đã thử quá nhiều lần. Vui lòng đợi một lát rồi thử lại.',
    );
  });

  testWidgets('TSectionHeading an nut khi onPressed null, TDiscountTag va CartLine khong tran', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TAppTheme.lightTheme,
        home: Scaffold(
          body: Column(
            children: [
              const TSectionHeading(title: 'Sản phẩm tương tự rất dài trên màn hẹp'),
              const TDiscountTag(discount: '-20%'),
              CartLine(
                item: CartItem(
                  id: '1',
                  title: 'Nước hoa hết hàng',
                  image: '',
                  quantity: 1,
                  price: 540000,
                  stock: 0,
                  available: true,
                  variationAttributes: const {'Dung tích': '50ml'},
                ),
                onSelected: (_) {},
                onQuantity: (_) {},
                onRemove: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Xem tất cả'), findsNothing);
    expect(find.text('-20%'), findsOneWidget);
    expect(find.text('Hết hàng'), findsOneWidget);
  });
}
