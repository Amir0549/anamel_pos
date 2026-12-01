import 'package:anamel_pos/models/product_model.dart';
import 'package:anamel_pos/screens/products_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Product _product({
  required int id,
  required String name,
  String description = '',
  List<String> images = const [],
  List<double?> sizeValues = const [22],
  VariantSizeType? sizeType = VariantSizeType.numericSize,
  int stock = 0,
  bool hasDiscount = false,
}) {
  return Product(
    id: id,
    name: name,
    description: description,
    categoryIDs: const [],
    image1: images.isNotEmpty ? images[0] : '',
    image2: images.length > 1 ? images[1] : '',
    image3: images.length > 2 ? images[2] : '',
    image4: images.length > 3 ? images[3] : '',
    variants: List.generate(
      sizeValues.length,
      (index) => ProductVariant(
        id: id * 10 + index,
        age: 'مقاس $index',
        salePrice: 100,
        discountPrice: hasDiscount ? 80 : null,
        purchasePrice: 50,
        colors: [
          ColorStock(
            id: id * 10 + index,
            colorName: 'أزرق',
            colorValue: 0xFF2196F3,
            stock: stock,
          ),
        ],
        sizeType: sizeType,
        valueFrom: sizeValues[index],
      ),
    ),
  );
}

void main() {
  testWidgets('filters products by selected missing information',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductsScreen(
            products: [
              _product(
                id: 1,
                name: 'وصف ناقص',
                images: ['image-1.png'],
              ),
              _product(
                id: 2,
                name: 'صور ناقصة',
                description: 'وصف',
              ),
              _product(
                id: 3,
                name: 'مقاس ناقص',
                description: 'وصف',
                images: ['image-3.png'],
                sizeType: null,
                sizeValues: const [null],
              ),
              _product(
                id: 4,
                name: 'مكتمل',
                description: 'وصف',
                images: ['image-4.png'],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تصفية النواقص'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الوصف الناقص'));
    await tester.tap(find.text('الصور'));
    await tester.tap(find.text('القيمة الرقمية (الأشهر أو السنتيمتر)'));
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();

    expect(find.text('وصف ناقص'), findsOneWidget);
    expect(find.text('صور ناقصة'), findsOneWidget);
    expect(find.text('مقاس ناقص'), findsOneWidget);
    expect(find.text('مكتمل'), findsNothing);

    await tester.tap(find.byTooltip('تصفية النواقص'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إزالة التصفية'));
    await tester.pumpAndSettle();

    expect(find.text('مكتمل'), findsOneWidget);
  });

  testWidgets('numeric-size filter includes products with incomplete variants',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductsScreen(
            products: [
              _product(
                id: 1,
                name: 'بدون قيمة مقاس',
                description: 'وصف',
                images: ['image-1.png'],
                sizeType: null,
                sizeValues: const [null],
              ),
              _product(
                id: 2,
                name: 'قيمة مقاس ناقصة',
                description: 'وصف',
                images: ['image-2.png'],
                sizeValues: const [null],
              ),
              _product(
                id: 3,
                name: 'متغير ناقص',
                description: 'وصف',
                images: ['image-3.png'],
                sizeValues: const [22, null],
              ),
              _product(
                id: 4,
                name: 'قيمة عمر ناقصة',
                description: 'وصف',
                images: ['image-4.png'],
                sizeType: VariantSizeType.ageMonths,
                sizeValues: const [null],
              ),
              _product(
                id: 5,
                name: 'قيم مكتملة',
                description: 'وصف',
                images: ['image-5.png'],
                sizeValues: const [22, 24],
              ),
              _product(
                id: 6,
                name: 'قيم عمرية مكتملة',
                description: 'وصف',
                images: ['image-6.png'],
                sizeType: VariantSizeType.ageMonths,
                sizeValues: const [3, 6],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تصفية النواقص'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('القيمة الرقمية (الأشهر أو السنتيمتر)'));
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();

    expect(find.text('بدون قيمة مقاس'), findsOneWidget);
    expect(find.text('قيمة مقاس ناقصة'), findsOneWidget);
    expect(find.text('متغير ناقص'), findsOneWidget);
    expect(find.text('قيمة عمر ناقصة'), findsOneWidget);
    expect(find.text('قيم مكتملة'), findsNothing);
    expect(find.text('قيم عمرية مكتملة'), findsNothing);
  });

  testWidgets('image filter uses the selected minimum image count',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductsScreen(
            products: [
              _product(
                id: 1,
                name: 'بلا صور',
                description: 'وصف',
              ),
              _product(
                id: 2,
                name: 'صورة واحدة',
                description: 'وصف',
                images: ['image-2.png'],
              ),
              _product(
                id: 3,
                name: 'صورتان',
                description: 'وصف',
                images: ['image-3a.png', 'image-3b.png'],
              ),
              _product(
                id: 4,
                name: 'أربع صور',
                description: 'وصف',
                images: [
                  'image-4a.png',
                  'image-4b.png',
                  'image-4c.png',
                  'image-4d.png',
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تصفية النواقص'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الصور'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('minimum-image-count')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();

    expect(find.text('بلا صور'), findsOneWidget);
    expect(find.text('صورة واحدة'), findsOneWidget);
    expect(find.text('صورتان'), findsNothing);
    expect(find.text('أربع صور'), findsNothing);
  });

  testWidgets('filters out-of-stock and discounted products together',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProductsScreen(
            products: [
              _product(
                id: 1,
                name: 'نفد وعليه خصم',
                description: 'وصف',
                images: ['image-1.png'],
                hasDiscount: true,
              ),
              _product(
                id: 2,
                name: 'متوفر وعليه خصم',
                description: 'وصف',
                images: ['image-2.png'],
                stock: 5,
                hasDiscount: true,
              ),
              _product(
                id: 3,
                name: 'متوفر بلا خصم',
                description: 'وصف',
                images: ['image-3.png'],
                stock: 5,
              ),
              _product(
                id: 4,
                name: 'نفد بلا خصم',
                description: 'وصف',
                images: ['image-4.png'],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('تصفية النواقص'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منتهية من المخزون'));
    await tester.tap(find.text('عليها خصم'));
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();

    expect(find.text('نفد وعليه خصم'), findsOneWidget);
    expect(find.text('متوفر وعليه خصم'), findsNothing);
    expect(find.text('متوفر بلا خصم'), findsNothing);
    expect(find.text('نفد بلا خصم'), findsNothing);

    await tester.tap(find.byTooltip('تصفية النواقص'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('منتهية من المخزون'));
    await tester.tap(find.text('بدون خصم'));
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();

    expect(find.text('نفد وعليه خصم'), findsNothing);
    expect(find.text('متوفر بلا خصم'), findsOneWidget);
    expect(find.text('نفد بلا خصم'), findsOneWidget);
  });
}
