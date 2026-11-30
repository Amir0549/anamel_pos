import 'package:anamel_pos/models/product_model.dart';
import 'package:anamel_pos/models/sale_model.dart';
import 'package:anamel_pos/models/transaction_model.dart';
import 'package:anamel_pos/services/database/customer_db.dart';
import 'package:anamel_pos/services/database/product/product_dao.dart';
import 'package:anamel_pos/services/database/sale_db.dart';
import 'package:anamel_pos/services/database/transaction_db.dart';
import 'package:anamel_pos/widgets/anamel_colors.dart';
import 'package:anamel_pos/widgets/sale_confirmation_dialog.dart';
import 'package:anamel_pos/widgets/shared/product_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../services/print/receipt_print_service.dart';
import '../widgets/dialogs/sales_widgets/category_filter_dialog.dart';
import '../widgets/dialogs/sales_widgets/price_filter_dialog.dart';
import '../widgets/dialogs/sales_widgets/receipt_paper_size_dialog.dart';
import '../widgets/dialogs/sales_widgets/receipt_print_confirm_dialog.dart';
import '../widgets/dialogs/sales_widgets/variant_filter_dialog.dart';
import '../widgets/dialogs/sales_widgets/variant_selection_dialog.dart';
import '../widgets/sales/cart_panel.dart';
import '../widgets/sales/category_bar.dart';

class SalesScreen extends StatefulWidget {
  final List<Product> cart;
  final double total;
  final String selectedCategory;
  final ValueChanged<String> onCategory;
  final ValueChanged<Product> onAdd;
  final ValueChanged<int> onRemove;
  final VoidCallback onSaleCompleted;
  final List<Product>? products;

  const SalesScreen({
    super.key,
    required this.cart,
    required this.total,
    required this.selectedCategory,
    required this.onCategory,
    required this.onAdd,
    required this.onRemove,
    required this.onSaleCompleted,
    this.products,
  });

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final ProductDao _productDao = ProductDao();

  List<Product> _products = [];
  List<String> _categories = [];
  Set<String> _selectedCategories = {};

  bool _isLoading = true;
  bool _isCompletingSale = false;

  // ============================================================
  // أسعار المنتجات المعدلة داخل الفاتورة
  // المفتاح = index داخل السلة
  // ============================================================

  final Map<int, double> _editedPrices = {};

  // ============================================================
  // نسبة الخصم
  // ============================================================

  double _discountPercent = 0;

  String _searchQuery = '';

  // ============================================================
  // فلترة حسب السعر
  // ============================================================
  double? _minPrice;
  double? _maxPrice;

  VariantFilterType? _variantFilterType;
  double? _variantFilterFrom;
  double? _variantFilterTo;

  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query.trim();
    });

    _loadProducts();
  }

  // ============================================================
  // الحسابات الحالية للفاتورة
  // ============================================================

  double get _subtotal {
    double result = 0;

    for (int i = 0; i < widget.cart.length; i++) {
      result += _priceForItem(i);
    }

    return result;
  }

  double get _discountAmount {
    return _subtotal * (_discountPercent / 100);
  }

  double get _finalTotal {
    return _subtotal - _discountAmount;
  }

  double _priceForItem(int index) {
    return _editedPrices[index] ?? widget.cart[index].effectiveSalePrice;
  }

  // ============================================================
  // عند تغيير سعر منتج من CartPanel
  // ============================================================

  void _onPriceChanged(int index, double price) {
    setState(() {
      _editedPrices[index] = price;
    });
  }

  // ============================================================
  // عند تغيير نسبة الخصم
  // ============================================================

  void _onDiscountChanged(double discount) {
    setState(() {
      _discountPercent = discount.clamp(0, 100).toDouble();
    });
  }

  // ============================================================
  // عند حذف عنصر من السلة
  // ============================================================

  void _onCartItemRemoved(int index) {
    final newPrices = <int, double>{};

    for (final entry in _editedPrices.entries) {
      if (entry.key == index) {
        continue;
      }

      if (entry.key > index) {
        newPrices[entry.key - 1] = entry.value;
      } else {
        newPrices[entry.key] = entry.value;
      }
    }

    _editedPrices
      ..clear()
      ..addAll(newPrices);

    widget.onRemove(index);
  }

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    if (widget.selectedCategory.isNotEmpty &&
        widget.selectedCategory != 'الكل') {
      _selectedCategories = widget.selectedCategory
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty && s != 'الكل')
          .toSet();
    } else {
      _selectedCategories = {};
    }

    _initData();
  }

  @override
  void didUpdateWidget(covariant SalesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.selectedCategory != widget.selectedCategory) {
      if (widget.selectedCategory.isEmpty ||
          widget.selectedCategory == 'الكل') {
        _selectedCategories.clear();
      } else {
        final parsed = widget.selectedCategory
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty && s != 'الكل')
            .toSet();

        _selectedCategories = parsed;
      }

      _loadProducts();
    }

    // تنظيف الأسعار المعدلة إذا تغيرت السلة الخارجية بشكل كبير.
    if (oldWidget.cart.length != widget.cart.length) {
      final validIndexes = <int>{};

      for (int i = 0; i < widget.cart.length; i++) {
        validIndexes.add(i);
      }

      _editedPrices.removeWhere(
        (index, _) => !validIndexes.contains(index),
      );
    }
  }

  // ============================================================
  // DATA
  // ============================================================

  Future<void> _initData() async {
    if (widget.products != null) {
      if (mounted) {
        setState(() {
          _products = widget.products!;
          _isLoading = false;
        });
      }

      return;
    }

    setState(() => _isLoading = true);

    try {
      await _productDao.seedInitialDataIfEmpty();

      final catRows = await _productDao.getCategories();

      if (mounted && catRows.isNotEmpty) {
        setState(() {
          _categories = [
            'الكل',
            ...catRows.map((c) => c['name'] as String),
          ];
        });
      }
    } catch (_) {}

    await _loadProducts();
  }

  bool _matchesPrice(Product product) {
    if (_minPrice == null && _maxPrice == null) return true;

    if (product.variants.isNotEmpty) {
      return product.variants.any((v) {
        final price = v.effectiveSalePrice;
        if (_minPrice != null && price < _minPrice!) return false;
        if (_maxPrice != null && price > _maxPrice!) return false;
        return true;
      });
    } else {
      final price = product.effectiveSalePrice;
      if (_minPrice != null && price < _minPrice!) return false;
      if (_maxPrice != null && price > _maxPrice!) return false;
      return true;
    }
  }

  bool _matchesVariantFilter(Product product) {
    final type = _variantFilterType;
    final filterFrom = _variantFilterFrom;
    final filterTo = _variantFilterTo;
    if (type == null || filterFrom == null || filterTo == null) return true;

    return product.variants.any((variant) {
      if (!variant.hasConfiguredSize) return false;

      final expectedType = type == VariantFilterType.age
          ? VariantSizeType.ageMonths
          : VariantSizeType.numericSize;
      if (variant.sizeType != expectedType) return false;

      final variantTo = variant.valueTo ?? variant.valueFrom!;
      return variant.valueFrom! <= filterTo && variantTo >= filterFrom;
    });
  }

  Future<void> _loadProducts() async {
    if (widget.products != null) {
      final query = _searchQuery.toLowerCase();

      final filteredProducts = widget.products!.where((product) {
        if (query.isNotEmpty) {
          final name = product.name.toLowerCase();
          final barcode = product.barcode.toLowerCase();
          if (!name.contains(query) && !barcode.contains(query)) {
            return false;
          }
        }

        return _matchesPrice(product) && _matchesVariantFilter(product);
      }).toList();

      if (mounted) {
        setState(() {
          _products = filteredProducts;
          _isLoading = false;
        });
      }

      return;
    }

    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final List<Product> prods;

      // ---------------------------------------------------------------
      // لا يوجد تصنيف محدد
      // ---------------------------------------------------------------

      if (_selectedCategories.isEmpty || _selectedCategories.contains('الكل')) {
        if (_searchQuery.isEmpty) {
          prods = await _productDao.getAll();
        } else {
          prods = await _productDao.search(_searchQuery);
        }
      }

      // ---------------------------------------------------------------
      // يوجد تصنيف + يوجد بحث
      // ---------------------------------------------------------------

      else {
        final categoryProducts = await _productDao.getByCategories(
          _selectedCategories.toList(),
        );

        if (_searchQuery.isEmpty) {
          prods = categoryProducts;
        } else {
          final query = _searchQuery.toLowerCase();

          prods = categoryProducts.where((product) {
            final name = product.name.toLowerCase();
            final barcode = product.barcode.toLowerCase();

            return name.contains(query) || barcode.contains(query);
          }).toList();
        }
      }

      final filteredProducts = prods
          .where(
            (product) =>
                _matchesPrice(product) && _matchesVariantFilter(product),
          )
          .toList();

      if (mounted) {
        setState(() {
          _products = filteredProducts;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _products = [];
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // CATEGORIES
  // ============================================================

  void _onCategoryRemoved(String category) {
    setState(() {
      _selectedCategories.remove(category);

      if (_selectedCategories.isEmpty) {
        widget.onCategory('الكل');
      } else if (_selectedCategories.length == 1) {
        widget.onCategory(_selectedCategories.first);
      } else {
        widget.onCategory(_selectedCategories.join(', '));
      }
    });

    _loadProducts();
  }

  void _onClearAllCategories() {
    setState(() {
      _selectedCategories.clear();
      widget.onCategory('الكل');
    });

    _loadProducts();
  }

  Future<void> _openFilterDialog() async {
    final availableCategories = _categories.where((c) => c != 'الكل').toList();

    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => CategoryFilterDialog(
        allCategories: availableCategories,
        initialSelected: _selectedCategories,
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectedCategories = Set.from(result);

        if (_selectedCategories.isEmpty) {
          widget.onCategory('الكل');
        } else if (_selectedCategories.length == 1) {
          widget.onCategory(_selectedCategories.first);
        } else {
          widget.onCategory(_selectedCategories.join(', '));
        }
      });

      _loadProducts();
    }
  }

  // ============================================================
  // PRICE FILTER
  // ============================================================

  Future<void> _openPriceFilterDialog() async {
    final result = await showDialog<PriceFilterResult>(
      context: context,
      builder: (ctx) => PriceFilterDialog(
        initialMinPrice: _minPrice,
        initialMaxPrice: _maxPrice,
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _minPrice = result.minPrice;
        _maxPrice = result.maxPrice;
      });

      _loadProducts();
    }
  }

  void _clearPriceFilter() {
    setState(() {
      _minPrice = null;
      _maxPrice = null;
    });

    _loadProducts();
  }

  Future<void> _openVariantFilterDialog() async {
    final result = await showDialog<VariantFilterResult>(
      context: context,
      builder: (ctx) => VariantFilterDialog(
        initialType: _variantFilterType,
        initialValueFrom: _variantFilterFrom,
        initialValueTo: _variantFilterTo,
      ),
    );

    if (result == null || !mounted) return;

    setState(() {
      _variantFilterType =
          result.valueFrom == null ? null : result.type;
      _variantFilterFrom = result.valueFrom;
      _variantFilterTo = result.valueTo;
    });
    _loadProducts();
  }

  void _clearVariantFilter() {
    setState(() {
      _variantFilterType = null;
      _variantFilterFrom = null;
      _variantFilterTo = null;
    });
    _loadProducts();
  }

  // ============================================================
  // PRODUCT SELECTION & STOCK VALIDATION
  // ============================================================

  int _getCartCountForProduct(int productId) {
    int count = 0;
    for (final item in widget.cart) {
      if (item.id == productId) {
        count++;
      }
    }
    return count;
  }

  int _getCartCountForItem({
    required int productId,
    int? variantId,
    int? colorId,
  }) {
    int count = 0;
    for (final item in widget.cart) {
      if (item.id != productId) continue;

      final variant = item.variants.isNotEmpty ? item.variants.first : null;
      final color = (variant != null && variant.colors.isNotEmpty)
          ? variant.colors.first
          : null;

      if (variantId != null && variant?.id != variantId) continue;
      if (colorId != null && color?.id != colorId) continue;

      count++;
    }
    return count;
  }

  Future<void> _onProductSelected(Product product) async {
    final inCartCount = _getCartCountForProduct(product.id);
    final remainingTotalStock = product.totalStock - inCartCount;

    if (product.totalStock <= 0 || remainingTotalStock <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'لا يمكن إضافة المزيد من "${product.name}"، المخزون المتوفر (${product.totalStock}) تم استنفاده بالكامل في السلة.',
            ),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    if (product.variants.isEmpty) {
      widget.onAdd(product);
      return;
    }

    final selectedProduct = await showDialog<Product>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ProductVariantSelectionDialog(
        product: product,
        cart: widget.cart,
      ),
    );

    if (selectedProduct != null && mounted) {
      final variant = selectedProduct.variants.isNotEmpty
          ? selectedProduct.variants.first
          : null;
      final color = (variant != null && variant.colors.isNotEmpty)
          ? variant.colors.first
          : null;

      final currentInCart = _getCartCountForItem(
        productId: selectedProduct.id,
        variantId: variant?.id,
        colorId: color?.id,
      );

      final maxStock =
          color?.stock ?? variant?.totalStock ?? selectedProduct.totalStock;

      if (currentInCart >= maxStock) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'لا يمكن إضافة المزيد من "${selectedProduct.name}"، المخزون المتوفر لهذا الصنف ($maxStock) تم استنفاده بالكامل في السلة.',
            ),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 2),
          ),
        );
        return;
      }

      widget.onAdd(selectedProduct);
    }
  }

  // ============================================================
  // COMPLETE SALE
  // ============================================================

  Future<void> _completeSale() async {
    if (_isCompletingSale || widget.cart.isEmpty) {
      return;
    }

    setState(() => _isCompletingSale = true);

    try {
      final cartItems = List<Product>.from(widget.cart);

      // ============================================================
      // تأكيد البيع باستخدام الإجمالي الحقيقي
      // بعد تعديل الأسعار والخصم
      // ============================================================

      final confirmation = await showDialog<SaleConfirmation>(
        context: context,
        builder: (_) => SaleConfirmationDialog(
          total: _finalTotal,
          itemCount: cartItems.length,
        ),
      );

      if (confirmation == null || !mounted) {
        return;
      }

      final now = DateTime.now();

      final saleDatabase = SaleDatabase.instance;

      final invoiceNumber = await saleDatabase.generateInvoiceNumber(now);

      final customer = confirmation.customer;

      // ============================================================
      // إنشاء عناصر البيع بالأسعار المعدلة
      // ============================================================

      final saleItems = <SaleItem>[];

      for (int i = 0; i < cartItems.length; i++) {
        saleItems.add(
          _toSaleItem(
            cartItems[i],
            i,
          ),
        );
      }

      // ============================================================
      // ملاحظة الخصم
      //
      // حتى نحتفظ بمعلومة الخصم مؤقتاً داخل الملاحظة
      // إلى أن نضيف حقل discount إلى SaleModel.
      // ============================================================

      String? saleNote = confirmation.note;

      if (_discountPercent > 0) {
        final discountText = 'خصم ${_discountPercent.toStringAsFixed(2)}% '
            '(${_discountAmount.toStringAsFixed(2)} دج)';

        saleNote = saleNote == null || saleNote.trim().isEmpty
            ? discountText
            : '$saleNote — $discountText';
      }

      // ============================================================
      // إنشاء البيع
      // ============================================================

      final sale = SaleModel(
        invoiceNumber: invoiceNumber,
        accountId: confirmation.account.id!,
        accountName: confirmation.account.name,
        customerId: customer?.id,
        customerName: customer?.name,
        createdAt: now,
        note: saleNote,
        items: saleItems,
        subtotal: _subtotal,
        discountPercent: _discountPercent,
        discountAmount: _discountAmount,
        totalAmount: _finalTotal,
      );

      final savedSale = await saleDatabase.recordSale(sale);

      // ============================================================
      // تسجيل الحركة المالية
      // ============================================================

      await TransactionDatabase.instance.recordTransaction(
        accountId: confirmation.account.id!,
        type: TransactionType.sale,
        amount: _finalTotal,
        note: confirmation.note ?? 'فاتورة مبيعات $invoiceNumber',
        invoiceId: invoiceNumber,
        customerOrSupplierId: customer?.id,
        saleId: savedSale.id,
        date: now,
      );

      // ============================================================
      // تحديث بيانات العميل
      // ============================================================

      if (customer != null) {
        final pointsSettings = await CustomerDatabase.getPointsSettings();

        final earnedPoints = pointsSettings.calculatePoints(_finalTotal);

        final updatedCustomer = customer.copyWith(
          points: customer.points + earnedPoints,
          totalSpent: customer.totalSpent + _finalTotal,
          lastVisit: now,
        );

        final updatedRows = await CustomerDatabase.updateCustomer(
          updatedCustomer,
        );

        if (updatedRows == 0) {
          throw StateError(
            'تعذر تحديث بيانات الزبون ${customer.name}.',
          );
        }
      }

      // ============================================================
      // نجاح البيع
      // ============================================================

      widget.onSaleCompleted();

      if (mounted) {
        setState(() {
          _editedPrices.clear();
          _discountPercent = 0;
        });
      }

      await _loadProducts();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم إتمام البيع — الفاتورة $invoiceNumber',
            ),
          ),
        );
      }

      // ============================================================
      // خيار طباعة فاتورة الزبون
      // 1. يظهر ديالوغ للمستخدم يسأله هل يطبع الفاتورة أم لا
      // 2. إذا وافق، يظهر ديالوغ لتحديد مقاس الورق (80مم، 58مم، A4، A5)
      // 3. إرسال الفاتورة للطباعة بالبيانات والمقاس المحدد
      // ============================================================
      if (mounted) {
        final shouldPrint = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogCtx) => ReceiptPrintConfirmDialog(
            invoiceNumber: invoiceNumber,
            totalAmount: savedSale.totalAmount,
            customerName: customer?.name,
          ),
        );

        if (shouldPrint == true && mounted) {
          final paperSize = await showDialog<ReceiptPaperSize>(
            context: context,
            barrierDismissible: false,
            builder: (dialogCtx) => const ReceiptPaperSizeDialog(),
          );

          if (paperSize != null && mounted) {
            try {
              await ReceiptPrintService.printReceipt(
                sale: savedSale,
                paperSize: paperSize,
              );
            } catch (printError) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('تعذرت طباعة الفاتورة: $printError'),
                    backgroundColor: Colors.red.shade700,
                  ),
                );
              }
            }
          }
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تعذر إتمام البيع: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCompletingSale = false);
      }
    }
  }

  // ============================================================
  // SALE ITEM
  // ============================================================

  SaleItem _toSaleItem(
    Product product,
    int cartIndex,
  ) {
    final variant = product.variants.isEmpty ? null : product.variants.first;

    final color =
        variant == null || variant.colors.isEmpty ? null : variant.colors.first;

    // السعر المعدل في الفاتورة،
    // أو السعر الأصلي إذا لم يتم تعديله.
    final unitPrice = _priceForItem(cartIndex);

    return SaleItem(
      productId: product.id,
      productName: product.name,
      variantId: variant?.id ?? 0,
      variantAge: variant?.age ?? '',
      colorId: color?.id ?? 0,
      colorValue: color?.colorValue ?? 0xFFFFFFFF,
      quantity: 1,
      unitPrice: unitPrice,
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CategoryBar(
                selectedCategories: _selectedCategories,
                onRemoveCategory: _onCategoryRemoved,
                onClearAll: _onClearAllCategories,
                onOpenFilter: _openFilterDialog,
                searchQuery: _searchQuery,
                onSearchChanged: _onSearchChanged,
                minPrice: _minPrice,
                maxPrice: _maxPrice,
                onOpenPriceFilter: _openPriceFilterDialog,
                onClearPriceFilter: _clearPriceFilter,
                variantFilterSummary: _variantFilterType == null
                    ? null
                    : '${_variantFilterType == VariantFilterType.age ? 'العمر بالأشهر' : 'المقاس'}: ${_variantFilterFrom!.toStringAsFixed(_variantFilterFrom == _variantFilterFrom!.roundToDouble() ? 0 : 1)} - ${_variantFilterTo!.toStringAsFixed(_variantFilterTo == _variantFilterTo!.roundToDouble() ? 0 : 1)}',
                onOpenVariantFilter: _openVariantFilterDialog,
                onClearVariantFilter: _clearVariantFilter,
              ),
              const SizedBox(height: 15),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AnamelColors.sageDark,
                          strokeWidth: 2.5,
                        ),
                      )
                    : _products.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 46,
                                  color: AnamelColors.sand,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  (_minPrice != null ||
                                          _maxPrice != null ||
                                          _variantFilterType != null)
                                      ? 'لا توجد منتجات تطابق الفلاتر المحددة'
                                      : 'لا توجد منتجات في هذا التصنيف',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AnamelColors.brown,
                                  ),
                                ),
                                if (_minPrice != null || _maxPrice != null) ...[
                                  const SizedBox(height: 10),
                                  TextButton.icon(
                                    onPressed: _clearPriceFilter,
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                      color: AnamelColors.sageDark,
                                    ),
                                    label: const Text(
                                      'إلغاء فلترة السعر',
                                      style: TextStyle(
                                        color: AnamelColors.sageDark,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                                if (_variantFilterType != null) ...[
                                  const SizedBox(height: 4),
                                  TextButton.icon(
                                    onPressed: _clearVariantFilter,
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                      color: AnamelColors.sageDark,
                                    ),
                                    label: const Text(
                                      'إلغاء فلترة العمر أو المقاس',
                                      style: TextStyle(
                                        color: AnamelColors.sageDark,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : GridView.builder(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 205,
                              mainAxisExtent: 220,
                              crossAxisSpacing: 13,
                              mainAxisSpacing: 13,
                            ),
                            itemCount: _products.length,
                            itemBuilder: (_, i) {
                              final product = _products[i];
                              final inCart =
                                  _getCartCountForProduct(product.id);
                              return ProductCard(
                                product: product,
                                inCartCount: inCart,
                                onTap: () => _onProductSelected(product),
                              ).animate().fadeIn().slideY(
                                    begin: 0.8,
                                  );
                            },
                          ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 17),
        SizedBox(
          width: 345,
          child: CartPanel(
            cart: widget.cart,
            total: _finalTotal,
            onRemove: _onCartItemRemoved,
            onCompleteSale: _completeSale,
            isCompletingSale: _isCompletingSale,
            onSalesUpdated: _loadProducts,

            // السعر المعدل
            onPriceChanged: _onPriceChanged,

            // نسبة الخصم
            onDiscountChanged: _onDiscountChanged,
          ),
        ),
      ],
    );
  }
}
