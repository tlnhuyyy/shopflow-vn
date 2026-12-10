import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:online_shop/app.dart';
import 'package:online_shop/features/authentication/screens/login/password_recovery.dart';
import 'package:online_shop/features/shop/products/widgets/product_attributes.dart';
import 'package:online_shop/utils/repository/product_model/variation_model.dart';

void main() {
  testWidgets('configuration error is visible without a Supabase client', (
    tester,
  ) async {
    await tester.pumpWidget(const ConfigurationErrorApp());
    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.textContaining('Chưa cấu hình Supabase'), findsOneWidget);
  });

  testWidgets('password reset rejects an invalid email before sending', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PasswordRecoveryScreen()));
    await tester.enterText(find.byType(TextFormField), 'email-khong-hop-le');
    await tester.tap(find.text('Gửi liên kết'));
    await tester.pump();

    expect(find.text('Vui lòng nhập địa chỉ email hợp lệ.'), findsOneWidget);
  });

  testWidgets('password recovery rejects short and mismatched passwords', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: PasswordRecoveryScreen(setPassword: true)),
    );

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '12345 ');
    await tester.enterText(fields.at(1), '12345');
    await tester.tap(find.text('Lưu mật khẩu'));
    await tester.pump();
    expect(find.text('Mật khẩu cần ít nhất 6 ký tự.'), findsOneWidget);

    await tester.enterText(fields.at(0), '123456');
    await tester.tap(find.text('Lưu mật khẩu'));
    await tester.pump();
    expect(find.text('Hai mật khẩu không khớp.'), findsOneWidget);
  });

  testWidgets('explicit variant selection waits for the customer', (
    tester,
  ) async {
    final defaultVariant = ProductVariantionsModel(
      id: '1',
      sku: 'SKU-1',
      isDefault: true,
      attributesValues: const {},
    );
    final otherVariant = ProductVariantionsModel(
      id: '2',
      sku: 'SKU-2',
      attributesValues: const {},
    );
    final selections = <ProductVariantionsModel?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductVariationSelector(
            selectDefault: false,
            productAttributes: const [],
            variations: [defaultVariant, otherVariant],
            onVariationSelected: selections.add,
          ),
        ),
      ),
    );
    expect(selections, isEmpty);

    await tester.tap(find.text('SKU-2'));
    await tester.pump();
    expect(selections, [otherVariant]);
  });
}
