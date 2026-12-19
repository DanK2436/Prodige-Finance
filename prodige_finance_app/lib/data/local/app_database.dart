import 'dart:convert';
import 'package:sqlite3/sqlite3.dart';
import 'package:uuid/uuid.dart';

/// Base de données locale SQLite (chiffrée via SQLCipher lorsque disponible).
/// Implémente l'intégralité du schéma 07_base_de_donnees.md + transactions atomiques.
class AppDatabase {
  AppDatabase._(this._db);

  final Database _db;
  static const _uuid = Uuid();

  Database get raw => _db;

  static AppDatabase openFile(String path, {String? encryptionKey}) {
    final db = sqlite3.open(path);
    if (encryptionKey != null && encryptionKey.isNotEmpty) {
      try {
        db.execute("PRAGMA key = '$encryptionKey';");
      } catch (_) {
        // SQLCipher non chargé sur cette plateforme de dev : on continue en mode dev local.
      }
    }
    final instance = AppDatabase._(db);
    instance.initSchema();
    return instance;
  }

  static AppDatabase openInMemory() {
    final db = sqlite3.openInMemory();
    final instance = AppDatabase._(db);
    instance.initSchema();
    return instance;
  }

  void close() => _db.dispose();

  void initSchema() {
    _db.execute('PRAGMA foreign_keys = ON;');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS company (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        address TEXT DEFAULT '',
        phone TEXT DEFAULT '',
        email TEXT DEFAULT '',
        tax_id TEXT DEFAULT '',
        currency TEXT NOT NULL DEFAULT 'CDF',
        logo_path TEXT,
        invoice_prefix TEXT DEFAULT 'FAC',
        default_tax_rate REAL DEFAULT 16,
        sector TEXT DEFAULT 'Commerce général',
        created_at TEXT,
        updated_at TEXT
      );

      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT,
        role TEXT NOT NULL CHECK(role IN ('owner','accountant','seller','viewer')),
        active INTEGER DEFAULT 1,
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT
      );

      CREATE TABLE IF NOT EXISTS categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('product','expense')),
        budget_limit INTEGER DEFAULT 0,
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS suppliers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT DEFAULT '',
        email TEXT DEFAULT '',
        address TEXT DEFAULT '',
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS customers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT DEFAULT '',
        email TEXT DEFAULT '',
        address TEXT DEFAULT '',
        tax_id TEXT DEFAULT '',
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS products (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        sku TEXT UNIQUE,
        barcode TEXT,
        category_id TEXT REFERENCES categories(id),
        supplier_id TEXT REFERENCES suppliers(id),
        unit TEXT DEFAULT 'pièce',
        purchase_price INTEGER NOT NULL DEFAULT 0,
        sale_price INTEGER NOT NULL DEFAULT 0,
        tax_rate REAL DEFAULT 0,
        stock_qty REAL NOT NULL DEFAULT 0,
        alert_qty REAL DEFAULT 5,
        avg_cost INTEGER DEFAULT 0,
        photo_path TEXT,
        is_service INTEGER DEFAULT 0,
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );
      CREATE INDEX IF NOT EXISTS idx_products_name ON products(name);
      CREATE INDEX IF NOT EXISTS idx_products_barcode ON products(barcode);

      CREATE TABLE IF NOT EXISTS stock_movements (
        id TEXT PRIMARY KEY,
        product_id TEXT NOT NULL REFERENCES products(id),
        type TEXT NOT NULL CHECK(type IN ('in','out','adjust','inventory')),
        quantity REAL NOT NULL,
        unit_cost INTEGER DEFAULT 0,
        reason TEXT DEFAULT '',
        ref_type TEXT,
        ref_id TEXT,
        user_id TEXT,
        created_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS invoices (
        id TEXT PRIMARY KEY,
        number TEXT UNIQUE NOT NULL,
        doc_type TEXT DEFAULT 'invoice' CHECK(doc_type IN ('invoice','quote','delivery','credit_note')),
        customer_id TEXT REFERENCES customers(id),
        issue_date TEXT NOT NULL,
        due_date TEXT,
        status TEXT NOT NULL DEFAULT 'draft'
          CHECK(status IN ('draft','sent','partial','paid','cancelled')),
        subtotal INTEGER DEFAULT 0,
        discount INTEGER DEFAULT 0,
        tax_total INTEGER DEFAULT 0,
        total INTEGER DEFAULT 0,
        paid_total INTEGER DEFAULT 0,
        currency TEXT DEFAULT 'CDF',
        notes TEXT DEFAULT '',
        user_id TEXT,
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS invoice_items (
        id TEXT PRIMARY KEY,
        invoice_id TEXT NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
        product_id TEXT REFERENCES products(id),
        description TEXT NOT NULL,
        quantity REAL NOT NULL,
        unit_price INTEGER NOT NULL,
        discount INTEGER DEFAULT 0,
        tax_rate REAL DEFAULT 0,
        line_total INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT CHECK(type IN ('cash','bank','mobile')),
        balance INTEGER DEFAULT 0,
        currency TEXT DEFAULT 'CDF',
        created_at TEXT,
        updated_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS payments (
        id TEXT PRIMARY KEY,
        invoice_id TEXT REFERENCES invoices(id),
        account_id TEXT REFERENCES accounts(id),
        amount INTEGER NOT NULL,
        method TEXT,
        paid_at TEXT NOT NULL,
        reference TEXT DEFAULT '',
        created_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS expenses (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        amount INTEGER NOT NULL,
        category_id TEXT REFERENCES categories(id),
        supplier_id TEXT REFERENCES suppliers(id),
        account_id TEXT REFERENCES accounts(id),
        method TEXT DEFAULT 'Espèces',
        receipt_path TEXT,
        note TEXT DEFAULT '',
        recurring_rule TEXT,
        created_at TEXT,
        updated_at TEXT,
        deleted_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS purchases (
        id TEXT PRIMARY KEY,
        number TEXT UNIQUE,
        supplier_id TEXT REFERENCES suppliers(id),
        date TEXT,
        total INTEGER DEFAULT 0,
        status TEXT DEFAULT 'received',
        notes TEXT DEFAULT '',
        created_at TEXT,
        sync_status TEXT DEFAULT 'pending'
      );

      CREATE TABLE IF NOT EXISTS purchase_items (
        id TEXT PRIMARY KEY,
        purchase_id TEXT REFERENCES purchases(id) ON DELETE CASCADE,
        product_id TEXT REFERENCES products(id),
        description TEXT,
        quantity REAL NOT NULL,
        unit_cost INTEGER NOT NULL
      );

      CREATE TABLE IF NOT EXISTS audit_log (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        action TEXT NOT NULL,
        entity TEXT NOT NULL,
        entity_id TEXT,
        before_json TEXT,
        after_json TEXT,
        created_at TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS settings (
        key TEXT PRIMARY KEY,
        value TEXT
      );

      CREATE TABLE IF NOT EXISTS sync_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        op TEXT CHECK(op IN ('upsert','delete')),
        payload TEXT,
        created_at TEXT NOT NULL,
        attempts INTEGER DEFAULT 0
      );
    ''');
  }

  T runInTransaction<T>(T Function() action) {
    _db.execute('BEGIN IMMEDIATE;');
    try {
      final result = action();
      _db.execute('COMMIT;');
      return result;
    } catch (e) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  void enqueueSync(String entity, String entityId, String op, Map<String, Object?> payload) {
    _db.execute(
      'INSERT INTO sync_queue (entity, entity_id, op, payload, created_at) VALUES (?, ?, ?, ?, ?)',
      [entity, entityId, op, jsonEncode(payload), DateTime.now().toUtc().toIso8601String()],
    );
  }

  void logAudit({
    String? userId,
    required String action,
    required String entity,
    String? entityId,
    Map<String, Object?>? before,
    Map<String, Object?>? after,
  }) {
    _db.execute(
      'INSERT INTO audit_log (id, user_id, action, entity, entity_id, before_json, after_json, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        _uuid.v4(),
        userId,
        action,
        entity,
        entityId,
        before == null ? null : jsonEncode(before),
        after == null ? null : jsonEncode(after),
        DateTime.now().toUtc().toIso8601String(),
      ],
    );
  }

  /// Date de la plus ancienne donnée enregistrée (toutes tables confondues).
  /// Sert de preuve d'usage pour l'essai : on ne peut pas garder ses données
  /// tout en remettant l'essai à zéro.
  DateTime? earliestRecordedActivity() {
    const tables = [
      'company', 'users', 'categories', 'suppliers', 'customers', 'products',
      'stock_movements', 'invoices', 'accounts', 'payments', 'expenses',
      'purchases', 'audit_log',
    ];
    DateTime? earliest;
    for (final table in tables) {
      try {
        final rows = _db.select('SELECT MIN(created_at) AS m FROM $table');
        final raw = rows.isEmpty ? null : rows.first['m'] as String?;
        final parsed = raw == null ? null : DateTime.tryParse(raw);
        if (parsed != null && (earliest == null || parsed.isBefore(earliest))) {
          earliest = parsed;
        }
      } catch (_) {
        // Table sans colonne created_at : ignorée.
      }
    }
    return earliest;
  }

  String? getSetting(String key) {
    final rows = _db.select('SELECT value FROM settings WHERE key = ?', [key]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  void setSetting(String key, String value) {
    _db.execute(
      'INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [key, value],
    );
  }

  /// Initialise les catégories, comptes de trésorerie et un jeu de données réaliste si la base est vierge.
  void seedDefaultData({required String companyName, required String currency, bool includeDemoData = true}) {
    final now = DateTime.now().toUtc();
    final nowIso = now.toIso8601String();

    final existingCompany = _db.select('SELECT id FROM company LIMIT 1');
    if (existingCompany.isEmpty) {
      _db.execute(
        '''INSERT INTO company (id, name, currency, invoice_prefix, default_tax_rate, sector, created_at, updated_at)
           VALUES (?, ?, ?, 'FAC', 16, 'Commerce général', ?, ?)''',
        [_uuid.v4(), companyName, currency, nowIso, nowIso],
      );
    }

    final existingAccounts = _db.select('SELECT id FROM accounts LIMIT 1');
    final cashId = _uuid.v4();
    final bankId = _uuid.v4();
    final mobileId = _uuid.v4();
    if (existingAccounts.isEmpty) {
      _db.execute(
        'INSERT INTO accounts (id, name, type, balance, currency, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [cashId, 'Caisse Principale', 'cash', includeDemoData ? 850000 : 0, currency, nowIso, nowIso],
      );
      _db.execute(
        'INSERT INTO accounts (id, name, type, balance, currency, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [bankId, 'Compte Bancaire', 'bank', includeDemoData ? 2450000 : 0, currency, nowIso, nowIso],
      );
      _db.execute(
        'INSERT INTO accounts (id, name, type, balance, currency, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [mobileId, 'Mobile Money', 'mobile', includeDemoData ? 620000 : 0, currency, nowIso, nowIso],
      );
    }

    final existingCategories = _db.select('SELECT id FROM categories LIMIT 1');
    final catProd1 = _uuid.v4();
    final catProd2 = _uuid.v4();
    final catExpTransport = _uuid.v4();
    final catExpRent = _uuid.v4();
    final catExpSalary = _uuid.v4();
    final catExpOther = _uuid.v4();

    if (existingCategories.isEmpty) {
      for (final row in [
        (catProd1, 'Électronique & Bureautique', 'product', 0),
        (catProd2, 'Fournitures & Accessoires', 'product', 0),
        (catExpTransport, 'Transport', 'expense', 300000),
        (catExpRent, 'Loyer', 'expense', 500000),
        (catExpSalary, 'Salaires', 'expense', 800000),
        (catExpOther, 'Autres', 'expense', 250000),
      ]) {
        _db.execute(
          'INSERT INTO categories (id, name, type, budget_limit, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)',
          [row.$1, row.$2, row.$3, row.$4, nowIso, nowIso],
        );
      }
    }

    if (!includeDemoData) return;
    final hasProducts = _db.select('SELECT id FROM products LIMIT 1');
    if (hasProducts.isNotEmpty) return;

    final cust1 = _uuid.v4();
    final cust2 = _uuid.v4();
    final cust3 = _uuid.v4();
    for (final c in [
      (cust1, 'Éts. Mwamba & Fils', '+243 812 345 678', 'contact@mwamba.cd', 'Av. Kasavubu 14, Kinshasa'),
      (cust2, 'Clinique Espoir', '+243 998 112 233', 'compta@clinique-espoir.cd', 'Blvd Lumumba 88, Lubumbashi'),
      (cust3, 'Boutique Kivu Express', '+243 854 776 890', 'kivu.express@mail.cd', 'Av. du Lac 22, Goma'),
    ]) {
      _db.execute(
        'INSERT INTO customers (id, name, phone, email, address, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [c.$1, c.$2, c.$3, c.$4, c.$5, nowIso, nowIso],
      );
    }

    final sup1 = _uuid.v4();
    final sup2 = _uuid.v4();
    for (final s in [
      (sup1, 'Congo Tech Distribution', '+243 810 220 330', 'ventes@congotech.cd', 'Gombe, Kinshasa'),
      (sup2, 'Africa Supply SARL', '+243 897 554 321', 'orders@africasupply.cd', 'Limete, Kinshasa'),
    ]) {
      _db.execute(
        'INSERT INTO suppliers (id, name, phone, email, address, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [s.$1, s.$2, s.$3, s.$4, s.$5, nowIso, nowIso],
      );
    }

    final prod1 = _uuid.v4();
    final prod2 = _uuid.v4();
    final prod3 = _uuid.v4();
    final prod4 = _uuid.v4();
    for (final p in [
      (prod1, 'Ordinateur Portable Pro 14"', 'SKU-PC14', '6001001001', catProd1, sup1, 'pièce', 850000, 1150000, 14.0, 4.0, 850000),
      (prod2, 'Imprimante Thermique 80mm', 'SKU-IMP80', '6001001002', catProd1, sup1, 'pièce', 140000, 210000, 22.0, 5.0, 140000),
      (prod3, 'Carton Papier A4 (5 rames)', 'SKU-A4', '6001001003', catProd2, sup2, 'carton', 45000, 65000, 3.0, 8.0, 45000),
      (prod4, 'Routeur Wi-Fi 6 Entreprise', 'SKU-WIFI6', '6001001004', catProd1, sup1, 'pièce', 110000, 165000, 18.0, 5.0, 110000),
    ]) {
      _db.execute(
        '''INSERT INTO products (id, name, sku, barcode, category_id, supplier_id, unit, purchase_price, sale_price, tax_rate, stock_qty, alert_qty, avg_cost, is_service, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 16, ?, ?, ?, 0, ?, ?)''',
        [p.$1, p.$2, p.$3, p.$4, p.$5, p.$6, p.$7, p.$8, p.$9, p.$10, p.$11, p.$12, nowIso, nowIso],
      );
      _db.execute(
        '''INSERT INTO stock_movements (id, product_id, type, quantity, unit_cost, reason, ref_type, created_at)
           VALUES (?, ?, 'in', ?, ?, 'Stock initial', 'inventory', ?)''',
        [_uuid.v4(), p.$1, p.$10, p.$8, nowIso],
      );
    }

    // Factures sur les derniers mois pour alimenter graphiques et KPI fidèlement à la maquette
    final invoicesSeed = [
      ('FAC-2026-0001', cust1, now.subtract(const Duration(days: 150)), 'paid', 1150000, 1150000, prod1, 'Ordinateur Portable Pro 14"', 1.0, 1150000),
      ('FAC-2026-0002', cust2, now.subtract(const Duration(days: 120)), 'paid', 1360000, 1360000, prod2, 'Imprimante Thermique 80mm', 6.0, 210000),
      ('FAC-2026-0003', cust1, now.subtract(const Duration(days: 90)), 'paid', 1480000, 1480000, prod1, 'Ordinateur Portable Pro 14"', 1.0, 1150000),
      ('FAC-2026-0004', cust3, now.subtract(const Duration(days: 60)), 'paid', 1920000, 1920000, prod4, 'Routeur Wi-Fi 6 Entreprise', 10.0, 165000),
      ('FAC-2026-0005', cust2, now.subtract(const Duration(days: 25)), 'paid', 2150000, 2150000, prod1, 'Ordinateur Portable Pro 14"', 2.0, 1075000),
      ('FAC-2026-0006', cust1, now.subtract(const Duration(days: 4)), 'paid', 2500000, 2500000, prod1, 'Ordinateur Portable Pro 14"', 2.0, 1250000),
      ('FAC-2026-0007', cust3, now.subtract(const Duration(days: 12)), 'partial', 650000, 300000, prod3, 'Carton Papier A4 (5 rames)', 10.0, 65000),
    ];

    for (final inv in invoicesSeed) {
      final invId = _uuid.v4();
      final issueStr = inv.$3.toIso8601String();
      final dueStr = inv.$3.add(const Duration(days: 10)).toIso8601String();
      _db.execute(
        '''INSERT INTO invoices (id, number, doc_type, customer_id, issue_date, due_date, status, subtotal, discount, tax_total, total, paid_total, currency, created_at, updated_at)
           VALUES (?, ?, 'invoice', ?, ?, ?, ?, ?, 0, 0, ?, ?, ?, ?, ?)''',
        // created_at = date d'insertion réelle (sert au calcul de l'essai), issue_date = date métier.
        [invId, inv.$1, inv.$2, issueStr, dueStr, inv.$4, inv.$5, inv.$5, inv.$6, currency, nowIso, nowIso],
      );
      _db.execute(
        '''INSERT INTO invoice_items (id, invoice_id, product_id, description, quantity, unit_price, discount, tax_rate, line_total)
           VALUES (?, ?, ?, ?, ?, ?, 0, 0, ?)''',
        [_uuid.v4(), invId, inv.$7, inv.$8, inv.$9, inv.$10, inv.$5],
      );
      // Sortie de stock valorisée au CMP : alimente le coût des marchandises vendues.
      final cost = _db.select('SELECT avg_cost FROM products WHERE id = ?', [inv.$7]);
      final unitCost = cost.isEmpty ? 0 : ((cost.first['avg_cost'] as num?) ?? 0).toInt();
      _db.execute(
        '''INSERT INTO stock_movements (id, product_id, type, quantity, unit_cost, reason, ref_type, ref_id, created_at)
           VALUES (?, ?, 'out', ?, ?, ?, 'invoice', ?, ?)''',
        [_uuid.v4(), inv.$7, inv.$9, unitCost, 'Facture ${inv.$1}', invId, nowIso],
      );
      if (inv.$6 > 0) {
        _db.execute(
          '''INSERT INTO payments (id, invoice_id, account_id, amount, method, paid_at, reference, created_at)
             VALUES (?, ?, ?, ?, 'Mobile Money', ?, ?, ?)''',
          [_uuid.v4(), invId, mobileId, inv.$6, issueStr, 'PAY-${inv.$1}', nowIso],
        );
      }
    }

    // Dépenses alignées sur les catégories de la maquette : Transport, Loyer, Salaires, Autres
    final expensesSeed = [
      (now.subtract(const Duration(days: 2)), 450000, catExpRent, 'Loyer boutique & bureau', bankId, 'Virement'),
      (now.subtract(const Duration(days: 5)), 420000, catExpSalary, 'Salaires équipe', bankId, 'Virement'),
      (now.subtract(const Duration(days: 8)), 195000, catExpTransport, 'Livraison & carburant', cashId, 'Espèces'),
      (now.subtract(const Duration(days: 10)), 135000, catExpOther, 'Internet, énergie & fournitures', mobileId, 'Mobile Money'),
    ];
    for (final exp in expensesSeed) {
      final d = exp.$1.toIso8601String();
      _db.execute(
        '''INSERT INTO expenses (id, date, amount, category_id, account_id, method, note, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)''',
        [_uuid.v4(), d, exp.$2, exp.$3, exp.$5, exp.$6, exp.$4, nowIso, nowIso],
      );
    }
  }
}
