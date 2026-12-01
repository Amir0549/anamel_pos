import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class AnamelDatabase {
  AnamelDatabase._();

  static final AnamelDatabase instance = AnamelDatabase._();

  static const String _databaseName = 'anamel.db';

  /// يجب رفع هذا الرقم عند أي تغيير مستقبلي في بنية قاعدة البيانات.
  static const int _databaseVersion = 5;

  Database? _database;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }

    _database = await _openDatabase();
    return _database!;
  }

  Future<Database> _openDatabase() async {
    // تهيئة SQLite لـ Desktop.
    databaseFactory = databaseFactoryFfi;

    final appDir = await getApplicationDocumentsDirectory();
    final storageDir = Directory(p.join(appDir.path, 'AnamelPOS'));
    await storageDir.create(recursive: true);

    final dbPath = p.join(storageDir.path, _databaseName);
    final legacyPath = p.join(await getDatabasesPath(), _databaseName);
    final databaseFile = File(dbPath);
    final legacyFile = File(legacyPath);

    if (!await databaseFile.exists() && await legacyFile.exists()) {
      await legacyFile.copy(dbPath);

      final legacyWalFile = File('$legacyPath-wal');
      if (await legacyWalFile.exists()) {
        await legacyWalFile.copy('$dbPath-wal');
      }
    }

    return openDatabase(
      dbPath,
      version: _databaseVersion,

      /// يتم تنفيذها مباشرة بعد فتح قاعدة البيانات.
      onConfigure: _onConfigure,

      /// إنشاء قاعدة البيانات لأول مرة.
      onCreate: _onCreate,

      /// ترقية قاعدة بيانات موجودة من إصدار إلى آخر.
      onUpgrade: _onUpgrade,

      /// مفيد عند اختبار تغييرات البنية أثناء التطوير.
      // onDowngrade: onDatabaseDowngradeDelete,
    );
  }

  // ===========================================================================
  // CONFIGURE
  // ===========================================================================

  Future<void> _onConfigure(Database db) async {
    // تفعيل Foreign Keys في SQLite.
    await db.execute('PRAGMA foreign_keys = ON;');
  }

  // ===========================================================================
  // ON CREATE
  // ===========================================================================

  Future<void> _onCreate(Database db, int version) async {
    // -------------------------------------------------------------------------
    // CATEGORIES
    // -------------------------------------------------------------------------

    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );
    ''');

    // -------------------------------------------------------------------------
    // PRODUCTS
    // -------------------------------------------------------------------------

    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        barcode TEXT UNIQUE,

        image1 TEXT,
        image2 TEXT,
        image3 TEXT,
        image4 TEXT,

        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
      );
    ''');

    // -------------------------------------------------------------------------
    // PRODUCT CATEGORIES
    //
    // Product <-> Category
    // المنتج يمكن أن يكون تابعاً لأكثر من تصنيف.
    // -------------------------------------------------------------------------

    await db.execute('''
      CREATE TABLE product_categories (
        product_id INTEGER NOT NULL,
        category_id INTEGER NOT NULL,

        PRIMARY KEY (product_id, category_id),

        FOREIGN KEY (product_id)
          REFERENCES products(id)
          ON DELETE CASCADE,

        FOREIGN KEY (category_id)
          REFERENCES categories(id)
          ON DELETE CASCADE
      );
    ''');

    // -------------------------------------------------------------------------
    // PRODUCT VARIANTS
    //
    // كل Variant يمثل عمراً معيناً للمنتج.
    //
    // السعر مرتبط بالعمر وليس باللون.
    // -------------------------------------------------------------------------

    await db.execute('''
      CREATE TABLE product_variants (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        product_id INTEGER NOT NULL,

        age TEXT NOT NULL,
        size_type TEXT,
        value_from REAL,
        value_to REAL,

        sale_price REAL NOT NULL DEFAULT 0 CHECK(sale_price >= 0),
        discount_price REAL CHECK(discount_price IS NULL OR discount_price >= 0),
        purchase_price REAL NOT NULL DEFAULT 0 CHECK(purchase_price >= 0),

        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,

        FOREIGN KEY (product_id)
          REFERENCES products(id)
          ON DELETE CASCADE,

        UNIQUE(product_id, age)
      );
    ''');

    // -------------------------------------------------------------------------
    // PRODUCT VARIANT COLORS
    //
    // كل سجل يمثل لوناً معيناً داخل عمر معين.
    //
    // stock هنا هو المخزون الفعلي.
    // -------------------------------------------------------------------------

    await db.execute('''
      CREATE TABLE product_variant_colors (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        variant_id INTEGER NOT NULL,

        color_name TEXT NOT NULL,
        color_value INTEGER NOT NULL,

        stock INTEGER NOT NULL DEFAULT 0 CHECK(stock >= 0),

        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,

        FOREIGN KEY (variant_id)
          REFERENCES product_variants(id)
          ON DELETE CASCADE,

        UNIQUE(variant_id, color_name)
      );
    ''');

    // -------------------------------------------------------------------------
    // INDEXES
    // -------------------------------------------------------------------------

    await _createIndexes(db);
  }

  // ===========================================================================
  // ON UPGRADE
  // ===========================================================================

  Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // -------------------------------------------------------------------------
    // VERSION 1
    //
    // هذه النسخة هي أول بنية لقاعدة البيانات.
    // -------------------------------------------------------------------------

    if (oldVersion < 1) {
      // في حالة إنشاء DB من إصدار 0 افتراضي.
      //
      // عادة onCreate يتكفل بذلك، لكن وجود الكود هنا يجعل
      // المهاجرات المستقبلية أكثر وضوحاً.
    }

    // -------------------------------------------------------------------------
    // VERSION 2
    //
    // إضافة عمود الباركود للمنتجات.
    // -------------------------------------------------------------------------

    if (oldVersion < 2) {
      try {
        await db.execute('ALTER TABLE products ADD COLUMN barcode TEXT;');
        await db.execute(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_products_barcode ON products(barcode);');
      } catch (_) {
        // في حال كان العمود أو الفهرس موجوداً مسبقاً
      }
    }

    // -------------------------------------------------------------------------
    // VERSION 3
    //
    // إضافة بيانات القياس الاختيارية للمتغيرات.
    // لا يتم افتراض أي قيم للمنتجات القديمة.
    // -------------------------------------------------------------------------

    if (oldVersion < 3) {
      await _addColumnIfMissing(db, 'product_variants', 'size_type', 'TEXT');
      await _addColumnIfMissing(db, 'product_variants', 'value_from', 'REAL');
      await _addColumnIfMissing(db, 'product_variants', 'value_to', 'REAL');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_product_variants_size_range
        ON product_variants(size_type, value_from, value_to);
      ''');
    }

    // -------------------------------------------------------------------------
    // VERSION 4
    //
    // إضافة عمود سعر الخصم الاختياري للمتغيرات.
    // -------------------------------------------------------------------------

    if (oldVersion < 4) {
      await _addColumnIfMissing(
        db,
        'product_variants',
        'discount_price',
        'REAL',
      );
    }

    // -------------------------------------------------------------------------
    // VERSION 5
    //
    // إضافة وصف نصي اختياري للمنتجات.
    // -------------------------------------------------------------------------

    if (oldVersion < 5) {
      await _addColumnIfMissing(
        db,
        'products',
        'description',
        "TEXT NOT NULL DEFAULT ''",
      );
    }
  }

  Future<void> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String type,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table);');
    if (columns.any((entry) => entry['name'] == column)) {
      return;
    }

    await db.execute('ALTER TABLE $table ADD COLUMN $column $type;');
  }

  // ===========================================================================
  // INDEXES
  // ===========================================================================

  Future<void> _createIndexes(Database db) async {
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_products_name
      ON products(name);
    ''');

    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_products_barcode
      ON products(barcode);
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_product_categories_product
      ON product_categories(product_id);
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_product_categories_category
      ON product_categories(category_id);
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_product_variants_product
      ON product_variants(product_id);
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_product_variants_age
      ON product_variants(age);
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_variant_colors_variant
      ON product_variant_colors(variant_id);
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_variant_colors_name
      ON product_variant_colors(color_name);
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_product_variants_size_range
      ON product_variants(size_type, value_from, value_to);
    ''');
  }

  // ===========================================================================
  // CLOSE
  // ===========================================================================

  Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
    }

    _database = null;
  }

  // ===========================================================================
  // DELETE DATABASE - DEVELOPMENT ONLY
  // ===========================================================================

  /// لا تستخدم هذه الدالة في نسخة الإنتاج.
  ///
  /// مفيدة أثناء التطوير عندما تريد إعادة إنشاء قاعدة البيانات
  /// من الصفر.
  Future<void> deleteDatabase() async {
    await close();

    databaseFactory = databaseFactoryFfi;

    final appDir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(appDir.path, 'AnamelPOS', _databaseName);

    final file = File(dbPath);

    if (await file.exists()) {
      await file.delete();
    }
  }
}
