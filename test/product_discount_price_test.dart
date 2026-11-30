import 'package:anamel_pos/models/product_model.dart';
import 'package:anamel_pos/screens/sales_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Product _discountedProduct({
  int id = 1,
  String name = 'فستان أطفال',
  double salePrice = 2000,
  double? discountPrice = 1500,
}) {
  return Product(
    id: id,
    name: name,
    categoryIDs: const [],
    image1: '',
    image2: '',
    image3: '',
    image4: '',
    variants: [
      ProductVariant(
        id: id,
        age: '2-3 سنوات',
        salePrice: salePrice,
        discountPrice: discountPrice,
        purchasePrice: 1000,
        colors: const [
          ColorStock(
            id: 1,
            colorName: 'وردي',
            colorValue: 0xFFE91E63,
            stock: 5,
          ),
        ],
      ),
    ],
  );
}

void main() {
  test('Product and ProductVariant expose discount and effective price', () {
    final discounted = _discountedProduct(salePrice: 2000, discountPrice: 1500);
    expect(discounted.hasDiscount, isTrue);
    expect(discounted.salePrice, 2000);
    expect(discounted.discountPrice, 1500);
    expect(discounted.effectiveSalePrice, 1500);
    expect(discounted.totalPrice, 1500);

    final clearedVariant =
        discounted.variants.first.copyWith(clearDiscountPrice: true);
    expect(clearedVariant.hasDiscount, isFalse);
    expect(clearedVariant.effectiveSalePrice, 2000);

    final invalidDiscount =
        _discountedProduct(salePrice: 2000, discountPrice: 2200);
    expect(invalidDiscount.hasDiscount, isFalse);
    expect(invalidDiscount.effectiveSalePrice, 2000);
  });

  testWidgets(
      'SalesScreen shows struck-through original price and discounted price in card and cart',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    final product = _discountedProduct(salePrice: 2000, discountPrice: 1500);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesScreen(
            cart: [product],
            total: product.effectiveSalePrice,
            selectedCategory: 'الكل',
            onCategory: (_) {},
            onAdd: (_) {},
            onRemove: (_) {},
            onSaleCompleted: () {},
            products: [product],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // ProductCard, CartPanel item, subtotal, and total all use 1500 دج
    expect(find.text('1500 دج'), findsNWidgets(4));
    expect(find.text('2000 دج'), findsNWidgets(2));

    final originalPriceTexts = tester.widgetList<Text>(find.text('2000 دج'));
    expect(
      originalPriceTexts
          .every((t) => t.style?.decoration == TextDecoration.lineThrough),
      isTrue,
    );
  });
}
