import 'package:anamel_pos/models/product_model.dart';
import 'package:anamel_pos/screens/inventory_screen.dart';
import 'package:anamel_pos/screens/purchase_screen.dart';
import 'package:anamel_pos/services/database/product/product_dao.dart';
import 'package:anamel_pos/widgets/anamel_colors.dart';
import 'package:anamel_pos/widgets/dialogs/product_screen/manage_categories_dialog.dart';
import 'package:anamel_pos/widgets/dialogs/product_screen/product_details_dialog.dart';
import 'package:anamel_pos/widgets/shared/product_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

enum _MissingProductInfo {
  description,
  images,
  numericSize,
}

enum _DiscountFilter {
  all,
  discounted,
  noDiscount,
}

class _ProductsFilterSelection {
  final Set<_MissingProductInfo> missingInfo;
  final int minimumImageCount;
  final bool outOfStockOnly;
  final _DiscountFilter discountFilter;

  const _ProductsFilterSelection({
    required this.missingInfo,
    required this.minimumImageCount,
    required this.outOfStockOnly,
    required this.discountFilter,
  });
}

class ProductsScreen extends StatefulWidget {
  final List<Product>? products;

  const ProductsScreen({
    super.key,
    this.products,
  });

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final ProductDao _productDao = ProductDao();
  final TextEditingController _searchController = TextEditingController();
  List<Product> _allProducts = [];
  List<Product> _products = [];
  bool _isLoading = true;
  String _searchQuery = '';
  Set<_MissingProductInfo> _missingInfoFilters = {};
  int _minimumImageCount = 1;
  bool _outOfStockOnly = false;
  _DiscountFilter _discountFilter = _DiscountFilter.all;

  void _onSearchChanged(String query) {
    final normalizedQuery = query.trim().toLowerCase();
    setState(() {
      _searchQuery = normalizedQuery;
      _applyFilters();
    });
  }

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> _filterProducts(List<Product> products, String query) {
    return products.where((product) {
      final matchesSearch = query.isEmpty ||
          product.name.toLowerCase().contains(query) ||
          product.barcode.toLowerCase().contains(query);
      final matchesMissingInfo = _missingInfoFilters.isEmpty ||
          _missingInfoFilters.any((filter) {
            switch (filter) {
              case _MissingProductInfo.description:
                return !product.hasDescription;
              case _MissingProductInfo.images:
                return product.imageCount < _minimumImageCount;
              case _MissingProductInfo.numericSize:
                return !product.hasNumericSize;
            }
          });
      final matchesStock = !_outOfStockOnly || product.totalStock <= 0;
      final matchesDiscount = switch (_discountFilter) {
        _DiscountFilter.all => true,
        _DiscountFilter.discounted => product.hasDiscount,
        _DiscountFilter.noDiscount => !product.hasDiscount,
      };
      return matchesSearch &&
          matchesMissingInfo &&
          matchesStock &&
          matchesDiscount;
    }).toList();
  }

  void _applyFilters() {
    _products = _filterProducts(_allProducts, _searchQuery);
  }

  int get _activeFilterCount =>
      _missingInfoFilters.length +
      (_outOfStockOnly ? 1 : 0) +
      (_discountFilter == _DiscountFilter.all ? 0 : 1);

  Future<void> _showMissingInfoFilters() async {
    var minimumImageCount = _minimumImageCount;
    var outOfStockOnly = _outOfStockOnly;
    var discountFilter = _discountFilter;
    final selection = await showDialog<_ProductsFilterSelection>(
      context: context,
      builder: (dialogContext) {
        final selected = Set<_MissingProductInfo>.from(_missingInfoFilters);

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('تصفية المنتجات'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'تظهر المنتجات المطابقة لكل مجموعة محددة.',
                    ),
                    const SizedBox(height: 8),
                    _buildMissingInfoCheckbox(
                      title: 'الوصف الناقص',
                      value: _MissingProductInfo.description,
                      selected: selected,
                      setDialogState: setDialogState,
                    ),
                    _buildMissingInfoCheckbox(
                      title: 'الصور',
                      value: _MissingProductInfo.images,
                      selected: selected,
                      setDialogState: setDialogState,
                    ),
                    _buildMissingInfoCheckbox(
                      title: 'القيمة الرقمية (الأشهر أو السنتيمتر)',
                      value: _MissingProductInfo.numericSize,
                      selected: selected,
                      setDialogState: setDialogState,
                    ),
                    if (selected.contains(_MissingProductInfo.images))
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('الحد الأدنى لعدد الصور'),
                          DropdownButton<int>(
                            key: const ValueKey('minimum-image-count'),
                            value: minimumImageCount,
                            items: List.generate(
                              4,
                              (index) => DropdownMenuItem(
                                value: index + 1,
                                child: Text('${index + 1}'),
                              ),
                            ),
                            onChanged: (value) {
                              if (value == null) return;
                              setDialogState(() {
                                minimumImageCount = value;
                              });
                            },
                          ),
                        ],
                      ),
                    const Divider(),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('منتهية من المخزون'),
                      value: outOfStockOnly,
                      onChanged: (checked) {
                        setDialogState(() {
                          outOfStockOnly = checked ?? false;
                        });
                      },
                    ),
                    const Divider(),
                    RadioListTile<_DiscountFilter>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('كل المنتجات'),
                      value: _DiscountFilter.all,
                      groupValue: discountFilter,
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          discountFilter = value;
                        });
                      },
                    ),
                    RadioListTile<_DiscountFilter>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('عليها خصم'),
                      value: _DiscountFilter.discounted,
                      groupValue: discountFilter,
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          discountFilter = value;
                        });
                      },
                    ),
                    RadioListTile<_DiscountFilter>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('بدون خصم'),
                      value: _DiscountFilter.noDiscount,
                      groupValue: discountFilter,
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          discountFilter = value;
                        });
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _ProductsFilterSelection(
                      missingInfo: {},
                      minimumImageCount: _minimumImageCount,
                      outOfStockOnly: false,
                      discountFilter: _DiscountFilter.all,
                    ),
                  ),
                  child: const Text('إزالة التصفية'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    _ProductsFilterSelection(
                      missingInfo: selected,
                      minimumImageCount: minimumImageCount,
                      outOfStockOnly: outOfStockOnly,
                      discountFilter: discountFilter,
                    ),
                  ),
                  child: const Text('تطبيق'),
                ),
              ],
            );
          },
        );
      },
    );

    if (selection != null && mounted) {
      setState(() {
        _missingInfoFilters = selection.missingInfo;
        _minimumImageCount = selection.minimumImageCount;
        _outOfStockOnly = selection.outOfStockOnly;
        _discountFilter = selection.discountFilter;
        _applyFilters();
      });
    }
  }

  Widget _buildMissingInfoCheckbox({
    required String title,
    required _MissingProductInfo value,
    required Set<_MissingProductInfo> selected,
    required StateSetter setDialogState,
  }) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      value: selected.contains(value),
      onChanged: (checked) {
        setDialogState(() {
          if (checked == true) {
            selected.add(value);
          } else {
            selected.remove(value);
          }
        });
      },
    );
  }

  Future<void> _loadProducts() async {
    if (widget.products != null) {
      setState(() {
        _allProducts = widget.products!;
        _products = _filterProducts(_allProducts, _searchQuery);
        _isLoading = false;
      });
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _productDao.seedInitialDataIfEmpty();
      final prods = await _productDao.getAll();
      if (mounted) {
        setState(() {
          _allProducts = prods;
          _applyFilters();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _allProducts = [];
          _products = [];
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _showManageCategoriesDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => const ManageCategoriesDialog(),
    );
    if (result == true) {
      _loadProducts();
    }
  }

  Future<void> _openPurchaseScreen() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => const PurchaseScreen(),
      ),
    );
    if (result == true) {
      _loadProducts();
    }
  }

  Future<void> _openInventoryScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InventoryScreen(
          initialProducts: _products.isNotEmpty ? _products : null,
        ),
      ),
    );
    _loadProducts();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AnamelColors.white,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(
          color: AnamelColors.border,
        ),
      ),
      child: Column(
        children: [
          _buildHeader(),
          const Divider(
            height: 1,
            color: AnamelColors.border,
          ),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AnamelColors.sageDark,
                      strokeWidth: 2.5,
                    ),
                  )
                : _products.isEmpty
                    ? _buildEmptyState()
                    : _buildProductsGrid(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(25, 22, 25, 20),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: AnamelColors.sage.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.inventory_2_rounded,
              color: AnamelColors.sageDark,
              size: 27,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المنتجات',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: AnamelColors.brown,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'إدارة المنتجات والمقاسات والألوان والمخزون.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AnamelColors.brown,
                  ),
                ),
              ],
            ),
          ),

          // البحث
          Container(
            width: 270,
            height: 45,
            decoration: BoxDecoration(
              color: AnamelColors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AnamelColors.border,
              ),
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'ابحث عن منتج أو باركود...',
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 20,
                ),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.only(top: 12),
              ),
              onChanged: _onSearchChanged,
            ),
          ),
          const SizedBox(width: 10),
          _buildMissingInfoFilterButton(),
          const SizedBox(width: 10),
          _buildActionButton(
            label: 'المخزون',
            icon: Icons.inventory_2_outlined,
            background: AnamelColors.sand.withValues(alpha: 0.35),
            foreground: AnamelColors.brown,
            onPressed: _openInventoryScreen,
          ),
          const SizedBox(width: 10),
          _buildActionButton(
            label: 'إدارة التصنيفات',
            icon: Icons.format_list_bulleted_rounded,
            background: AnamelColors.ivory,
            foreground: AnamelColors.brown,
            onPressed: _showManageCategoriesDialog,
          ),
          const SizedBox(width: 10),
          _buildActionButton(
            label: 'فاتورة شراء',
            icon: Icons.shopping_bag_rounded,
            background: AnamelColors.sageDark,
            foreground: AnamelColors.white,
            onPressed: _openPurchaseScreen,
          ),
        ],
      ),
    );
  }

  Widget _buildMissingInfoFilterButton() {
    return Tooltip(
      message: 'تصفية النواقص',
      child: Material(
        color: _activeFilterCount == 0
            ? AnamelColors.ivory
            : AnamelColors.sage.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _showMissingInfoFilters,
          child: SizedBox(
            width: 45,
            height: 45,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(
                  Icons.filter_alt_outlined,
                  color: AnamelColors.brown,
                ),
                if (_activeFilterCount > 0)
                  Positioned(
                    top: 3,
                    right: 3,
                    child: Container(
                      width: 17,
                      height: 17,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: AnamelColors.sageDark,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$_activeFilterCount',
                        style: const TextStyle(
                          color: AnamelColors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color background,
    required Color foreground,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 17,
            vertical: 12,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 19,
                color: foreground,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProductsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount;

        if (constraints.maxWidth >= 1400) {
          crossAxisCount = 5;
        } else if (constraints.maxWidth >= 1100) {
          crossAxisCount = 4;
        } else if (constraints.maxWidth >= 800) {
          crossAxisCount = 3;
        } else {
          crossAxisCount = 2;
        }

        return GridView.builder(
          padding: const EdgeInsets.all(22),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 15,
            mainAxisSpacing: 15,
            childAspectRatio: 0.82,
          ),
          itemCount: _products.length,
          itemBuilder: (context, index) {
            final product = _products[index];

            return ProductCard(
              product: product,
              onTap: () {
                _showProductDetails(product);
              },
            );
          },
        ).animate(delay: 80.ms).fadeIn().slideY(begin: 0.2);
      },
    );
  }

  Widget _buildEmptyState() {
    final hasSearchQuery = _searchQuery.isNotEmpty;
    final hasActiveFilters = hasSearchQuery || _activeFilterCount > 0;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AnamelColors.sage.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              size: 42,
              color: AnamelColors.sageDark,
            ),
          ),
          const SizedBox(height: 15),
          Text(
            hasActiveFilters ? 'لا توجد نتائج مطابقة' : 'لا توجد منتجات بعد',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AnamelColors.brown,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasActiveFilters
                ? 'جرّب تعديل البحث أو خيارات تصفية النواقص.'
                : 'ابدأ بإضافة أول منتج إلى متجرك.',
            style: TextStyle(
              color: AnamelColors.brown,
            ),
          ),
          if (!hasActiveFilters) ...[
            const SizedBox(height: 18),
            _buildActionButton(
              label: 'شراء بضاعة / إضافة منتجات',
              icon: Icons.shopping_bag_rounded,
              background: AnamelColors.sageDark,
              foreground: AnamelColors.white,
              onPressed: _openPurchaseScreen,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showProductDetails(Product product) async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => ProductDetailsDialog(product: product),
    );
    if (deleted == true) {
      _loadProducts();
    }
  }
}
