import 'dart:convert';
import 'package:uuid/uuid.dart';
import '../../domain/models/entities.dart';
import '../local/app_database.dart';
import '../../core/utils/money.dart';

class FinanceRepository {
  FinanceRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  // ===========================================================================
  // Entreprise & Paramètres
  // ===========================================================================
  CompanyInfo getCompany() {
    final rows = _db.raw.select('SELECT * FROM company LIMIT 1');
    if (rows.isEmpty) {
      return const CompanyInfo(id: 'default', name: 'Mon Entreprise');
    }
    final r = rows.first;
    return CompanyInfo(
      id: r['id'] as String,
      name: r['name'] as String,
      address: (r['address'] as String?) ?? '',
      phone: (r['phone'] as String?) ?? '',
      email: (r['email'] as String?) ?? '',
      taxId: (r['tax_id'] as String?) ?? '',
      currency: (r['currency'] as String?) ?? 'CDF',
      logoPath: r['logo_path'] as String?,
      invoicePrefix: (r['invoice_prefix'] as String?) ?? 'FAC',
      defaultTaxRate: ((r['default_tax_rate'] as num?) ?? 16).toDouble(),
      sector: (r['sector'] as String?) ?? 'Commerce général',
    );
  }

  void saveCompany(CompanyInfo info, {String? userId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.runInTransaction(() {
      final existing = _db.raw.select('SELECT id FROM company LIMIT 1');
      if (existing.isEmpty) {
        _db.raw.execute(
          '''INSERT INTO company (id, name, address, phone, email, tax_id, currency, logo_path, invoice_prefix, default_tax_rate, sector, created_at, updated_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
          [
            info.id == 'default' ? _uuid.v4() : info.id,
            info.name,
            info.address,
            info.phone,
            info.email,
            info.taxId,
            info.currency,
            info.logoPath,
            info.invoicePrefix,
            info.defaultTaxRate,
            info.sector,
            now,
            now,
          ],
        );
      } else {
        _db.raw.execute(
          '''UPDATE company SET name = ?, address = ?, phone = ?, email = ?, tax_id = ?,
             currency = ?, logo_path = ?, invoice_prefix = ?, default_tax_rate = ?, sector = ?, updated_at = ?
             WHERE id = ?''',
          [
            info.name,
            info.address,
            info.phone,
            info.email,
            info.taxId,
            info.currency,
            info.logoPath,
            info.invoicePrefix,
            info.defaultTaxRate,
            info.sector,
            now,
            existing.first['id'],
          ],
        );
      }
      _db.logAudit(
        userId: userId,
        action: 'update_company',
        entity: 'company',
        after: {'name': info.name, 'currency': info.currency},
      );
    });
  }

  List<AppUser> listUsers() {
    final rows = _db.raw.select(
      'SELECT * FROM users WHERE deleted_at IS NULL ORDER BY name ASC',
    );
    return [
      for (final r in rows)
        AppUser(
          id: r['id'] as String,
          name: r['name'] as String,
          email: (r['email'] as String?) ?? '',
          role: AppRole.fromCode(r['role'] as String?),
          active: (r['active'] as int? ?? 1) == 1,
        ),
    ];
  }

  void saveUser(AppUser user, {String? actorId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    final id = user.id.isEmpty ? _uuid.v4() : user.id;
    _db.runInTransaction(() {
      _db.raw.execute(
        '''INSERT INTO users (id, name, email, role, active, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT(id) DO UPDATE SET
             name = excluded.name,
             email = excluded.email,
             role = excluded.role,
             active = excluded.active,
             updated_at = excluded.updated_at''',
        [id, user.name, user.email, user.role.code, user.active ? 1 : 0, now, now],
      );
      _db.logAudit(
        userId: actorId,
        action: 'upsert_user',
        entity: 'users',
        entityId: id,
        after: {'name': user.name, 'role': user.role.code, 'active': user.active},
      );
    });
  }

  List<CategoryItem> listCategories({String? type}) {
    final rows = type == null
        ? _db.raw.select('SELECT * FROM categories WHERE deleted_at IS NULL ORDER BY name ASC')
        : _db.raw.select(
            'SELECT * FROM categories WHERE deleted_at IS NULL AND type = ? ORDER BY name ASC',
            [type],
          );
    return [
      for (final r in rows)
        CategoryItem(
          id: r['id'] as String,
          name: r['name'] as String,
          type: r['type'] as String,
          budgetLimitMinor: (r['budget_limit'] as int?) ?? 0,
        ),
    ];
  }

  CategoryItem saveCategory({
    String? id,
    required String name,
    required String type,
    int budgetLimitMinor = 0,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    final catId = (id == null || id.isEmpty) ? _uuid.v4() : id;
    _db.raw.execute(
      '''INSERT INTO categories (id, name, type, budget_limit, created_at, updated_at, sync_status)
         VALUES (?, ?, ?, ?, ?, ?, 'pending')
         ON CONFLICT(id) DO UPDATE SET
           name = excluded.name,
           budget_limit = excluded.budget_limit,
           updated_at = excluded.updated_at,
           sync_status = 'pending' ''',
      [catId, name.trim(), type, budgetLimitMinor, now, now],
    );
    _db.enqueueSync('categories', catId, 'upsert', {'id': catId, 'name': name, 'type': type});
    return CategoryItem(id: catId, name: name.trim(), type: type, budgetLimitMinor: budgetLimitMinor);
  }

  // ===========================================================================
  // Tableau de bord
  // ===========================================================================
  DashboardSummary getDashboardSummary({required DateTime from, required DateTime to}) {
    final fromIso = from.toUtc().toIso8601String();
    final toIso = to.toUtc().toIso8601String();

    final revRow = _db.raw.select(
      '''SELECT COALESCE(SUM(total), 0) AS rev
         FROM invoices
         WHERE deleted_at IS NULL
           AND doc_type = 'invoice'
           AND status IN ('sent', 'partial', 'paid')
           AND issue_date >= ? AND issue_date <= ?''',
      [fromIso, toIso],
    ).first;
    final revenueMinor = (revRow['rev'] as num?)?.toInt() ?? 0;

    final expRow = _db.raw.select(
      '''SELECT COALESCE(SUM(amount), 0) AS exp
         FROM expenses
         WHERE deleted_at IS NULL
           AND date >= ? AND date <= ?''',
      [fromIso, toIso],
    ).first;
    final expensesMinor = (expRow['exp'] as num?)?.toInt() ?? 0;

    // Coût des marchandises vendues : sorties de stock des factures de la période, valorisées
    // au CMP du moment de la vente. Les achats de stock ne sont pas des dépenses : sans ce
    // coût, le résultat net serait égal au chiffre d'affaires moins les seules charges.
    final cogsRow = _db.raw.select(
      '''SELECT COALESCE(SUM(sm.quantity * sm.unit_cost), 0) AS cogs
         FROM stock_movements sm
         JOIN invoices i ON i.id = sm.ref_id
         WHERE sm.ref_type = 'invoice' AND sm.type = 'out'
           AND i.deleted_at IS NULL
           AND i.doc_type = 'invoice'
           AND i.status IN ('sent', 'partial', 'paid')
           AND i.issue_date >= ? AND i.issue_date <= ?''',
      [fromIso, toIso],
    ).first;
    final costOfGoodsMinor = (cogsRow['cogs'] as num?)?.round() ?? 0;

    final recRow = _db.raw.select(
      '''SELECT COALESCE(SUM(total - paid_total), 0) AS rec
         FROM invoices
         WHERE deleted_at IS NULL
           AND doc_type = 'invoice'
           AND status IN ('sent', 'partial')''',
    ).first;
    final receivablesMinor = (recRow['rec'] as num?)?.toInt() ?? 0;

    final payRow = _db.raw.select(
      '''SELECT COALESCE(SUM(total), 0) AS pay
         FROM purchases
         WHERE status = 'draft' ''',
    ).first;
    final payablesMinor = (payRow['pay'] as num?)?.toInt() ?? 0;

    final products = listProducts();
    var stockValueMinor = 0;
    var lowStockCount = 0;
    var physicalCount = 0;
    var healthyCount = 0;
    for (final p in products) {
      stockValueMinor += p.stockValuationMinor;
      if (!p.isService) {
        physicalCount++;
        if (p.isLowStock) {
          lowStockCount++;
        } else {
          healthyCount++;
        }
      }
    }
    final stockFillRate = physicalCount == 0 ? 1.0 : healthyCount / physicalCount;

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final overdueRow = _db.raw.select(
      '''SELECT COUNT(*) AS cnt FROM invoices
         WHERE deleted_at IS NULL
           AND doc_type = 'invoice'
           AND status IN ('sent', 'partial')
           AND due_date IS NOT NULL AND due_date < ?''',
      [nowIso],
    ).first;
    final overdueInvoicesCount = (overdueRow['cnt'] as num?)?.toInt() ?? 0;

    // Évolution mensuelle sur les 6 derniers mois
    final now = DateTime.now();
    const monthNames = ['Jan', 'Fév', 'Mar', 'Avr', 'Mai', 'Juin', 'Juil', 'Août', 'Sep', 'Oct', 'Nov', 'Déc'];
    final monthlySales = <({String label, int revenueMinor, int expenseMinor})>[];
    for (var offset = 5; offset >= 0; offset--) {
      final monthDate = DateTime(now.year, now.month - offset, 1);
      final nextMonth = DateTime(monthDate.year, monthDate.month + 1, 1);
      final mStart = monthDate.toUtc().toIso8601String();
      final mEnd = nextMonth.toUtc().toIso8601String();

      final mRev = _db.raw.select(
        '''SELECT COALESCE(SUM(total), 0) AS s FROM invoices
           WHERE deleted_at IS NULL AND doc_type = 'invoice'
             AND status IN ('sent', 'partial', 'paid')
             AND issue_date >= ? AND issue_date < ?''',
        [mStart, mEnd],
      ).first['s'] as num? ?? 0;

      final mExp = _db.raw.select(
        '''SELECT COALESCE(SUM(amount), 0) AS s FROM expenses
           WHERE deleted_at IS NULL AND date >= ? AND date < ?''',
        [mStart, mEnd],
      ).first['s'] as num? ?? 0;

      monthlySales.add((
        label: monthNames[monthDate.month - 1],
        revenueMinor: mRev.toInt(),
        expenseMinor: mExp.toInt(),
      ));
    }

    // Répartition des dépenses par catégorie
    final expBreakdownRows = _db.raw.select(
      '''SELECT COALESCE(c.name, 'Autres') AS cat, COALESCE(SUM(e.amount), 0) AS total
         FROM expenses e
         LEFT JOIN categories c ON c.id = e.category_id
         WHERE e.deleted_at IS NULL AND e.date >= ? AND e.date <= ?
         GROUP BY cat
         ORDER BY total DESC''',
      [fromIso, toIso],
    );
    final expenseBreakdown = [
      for (final r in expBreakdownRows)
        (
          category: r['cat'] as String,
          amountMinor: (r['total'] as num).toInt(),
        ),
    ];

    // Top produits vendus
    final topRows = _db.raw.select(
      '''SELECT ii.description AS name, COALESCE(SUM(ii.quantity), 0) AS qty, COALESCE(SUM(ii.line_total), 0) AS total
         FROM invoice_items ii
         INNER JOIN invoices i ON i.id = ii.invoice_id
         WHERE i.deleted_at IS NULL AND i.doc_type = 'invoice' AND i.status IN ('sent', 'partial', 'paid')
         GROUP BY ii.description
         ORDER BY total DESC
         LIMIT 5''',
    );
    final topProducts = [
      for (final r in topRows)
        (
          name: r['name'] as String,
          qtySold: (r['qty'] as num).toDouble(),
          totalMinor: (r['total'] as num).toInt(),
        ),
    ];

    return DashboardSummary(
      revenueMinor: revenueMinor,
      expensesMinor: expensesMinor,
      netProfitMinor: revenueMinor - costOfGoodsMinor - expensesMinor,
      costOfGoodsMinor: costOfGoodsMinor,
      receivablesMinor: receivablesMinor,
      payablesMinor: payablesMinor,
      stockValueMinor: stockValueMinor,
      stockFillRate: stockFillRate,
      lowStockCount: lowStockCount,
      overdueInvoicesCount: overdueInvoicesCount,
      monthlySales: monthlySales,
      expenseBreakdown: expenseBreakdown,
      topProducts: topProducts,
    );
  }

  // ===========================================================================
  // Stocks & Produits
  // ===========================================================================
  List<Product> listProducts({String query = '', String? categoryId, bool lowStockOnly = false}) {
    final sql = StringBuffer('''
      SELECT p.*, c.name AS category_name
      FROM products p
      LEFT JOIN categories c ON c.id = p.category_id
      WHERE p.deleted_at IS NULL
    ''');
    final args = <Object?>[];

    if (query.trim().isNotEmpty) {
      final like = '%${query.trim().toLowerCase()}%';
      sql.write(' AND (LOWER(p.name) LIKE ? OR LOWER(COALESCE(p.sku, \'\')) LIKE ? OR LOWER(COALESCE(p.barcode, \'\')) LIKE ?)');
      args.addAll([like, like, like]);
    }
    if (categoryId != null && categoryId.isNotEmpty) {
      sql.write(' AND p.category_id = ?');
      args.add(categoryId);
    }
    if (lowStockOnly) {
      sql.write(' AND p.is_service = 0 AND p.stock_qty <= p.alert_qty');
    }
    sql.write(' ORDER BY p.name ASC');

    final rows = _db.raw.select(sql.toString(), args);
    return [
      for (final r in rows)
        Product(
          id: r['id'] as String,
          name: r['name'] as String,
          sku: (r['sku'] as String?) ?? '',
          barcode: (r['barcode'] as String?) ?? '',
          categoryId: r['category_id'] as String?,
          categoryName: r['category_name'] as String?,
          supplierId: r['supplier_id'] as String?,
          unit: (r['unit'] as String?) ?? 'pièce',
          purchasePriceMinor: (r['purchase_price'] as num?)?.toInt() ?? 0,
          salePriceMinor: (r['sale_price'] as num?)?.toInt() ?? 0,
          taxRate: (r['tax_rate'] as num?)?.toDouble() ?? 0,
          stockQty: (r['stock_qty'] as num?)?.toDouble() ?? 0,
          alertQty: (r['alert_qty'] as num?)?.toDouble() ?? 5,
          avgCostMinor: (r['avg_cost'] as num?)?.toInt() ?? 0,
          photoPath: r['photo_path'] as String?,
          isService: ((r['is_service'] as int?) ?? 0) == 1,
        ),
    ];
  }

  Product saveProduct(Product product, {String? userId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    final isNew = product.id.isEmpty;
    final id = isNew ? _uuid.v4() : product.id;
    final avgCost = product.avgCostMinor > 0 ? product.avgCostMinor : product.purchasePriceMinor;

    _db.runInTransaction(() {
      if (isNew) {
        _db.raw.execute(
          '''INSERT INTO products (
               id, name, sku, barcode, category_id, supplier_id, unit,
               purchase_price, sale_price, tax_rate, stock_qty, alert_qty,
               avg_cost, photo_path, is_service, created_at, updated_at, sync_status
             ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending')''',
          [
            id,
            product.name.trim(),
            product.sku.trim().isEmpty ? null : product.sku.trim(),
            product.barcode.trim().isEmpty ? null : product.barcode.trim(),
            product.categoryId,
            product.supplierId,
            product.unit,
            product.purchasePriceMinor,
            product.salePriceMinor,
            product.taxRate,
            product.stockQty,
            product.alertQty,
            avgCost,
            product.photoPath,
            product.isService ? 1 : 0,
            now,
            now,
          ],
        );
        if (!product.isService && product.stockQty > 0) {
          _db.raw.execute(
            '''INSERT INTO stock_movements (id, product_id, type, quantity, unit_cost, reason, ref_type, user_id, created_at)
               VALUES (?, ?, 'in', ?, ?, 'Stock initial', 'inventory', ?, ?)''',
            [_uuid.v4(), id, product.stockQty, product.purchasePriceMinor, userId, now],
          );
        }
      } else {
        _db.raw.execute(
          '''UPDATE products SET
               name = ?, sku = ?, barcode = ?, category_id = ?, supplier_id = ?, unit = ?,
               purchase_price = ?, sale_price = ?, tax_rate = ?, alert_qty = ?,
               photo_path = ?, is_service = ?, updated_at = ?, sync_status = 'pending'
             WHERE id = ?''',
          [
            product.name.trim(),
            product.sku.trim().isEmpty ? null : product.sku.trim(),
            product.barcode.trim().isEmpty ? null : product.barcode.trim(),
            product.categoryId,
            product.supplierId,
            product.unit,
            product.purchasePriceMinor,
            product.salePriceMinor,
            product.taxRate,
            product.alertQty,
            product.photoPath,
            product.isService ? 1 : 0,
            now,
            id,
          ],
        );
      }
      _db.enqueueSync('products', id, 'upsert', {'id': id, 'name': product.name});
      _db.logAudit(
        userId: userId,
        action: isNew ? 'create_product' : 'update_product',
        entity: 'products',
        entityId: id,
        after: {'name': product.name, 'sale_price': product.salePriceMinor},
      );
    });

    return Product(
      id: id,
      name: product.name.trim(),
      sku: product.sku.trim(),
      barcode: product.barcode.trim(),
      categoryId: product.categoryId,
      supplierId: product.supplierId,
      unit: product.unit,
      purchasePriceMinor: product.purchasePriceMinor,
      salePriceMinor: product.salePriceMinor,
      taxRate: product.taxRate,
      stockQty: product.stockQty,
      alertQty: product.alertQty,
      avgCostMinor: avgCost,
      photoPath: product.photoPath,
      isService: product.isService,
    );
  }

  /// Mouvement de stock atomique : 'in' | 'out' | 'adjust' | 'inventory'.
  void recordStockMovement({
    required String productId,
    required String type,
    required double quantity,
    int unitCostMinor = 0,
    String reason = '',
    String? userId,
  }) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.runInTransaction(() {
      final rows = _db.raw.select('SELECT stock_qty, avg_cost, purchase_price FROM products WHERE id = ?', [productId]);
      if (rows.isEmpty) throw StateError('Produit introuvable');
      final currentQty = (rows.first['stock_qty'] as num).toDouble();
      final currentAvg = (rows.first['avg_cost'] as num?)?.toInt() ?? 0;
      final cost = unitCostMinor > 0 ? unitCostMinor : ((rows.first['purchase_price'] as num?)?.toInt() ?? 0);

      double nextQty = currentQty;
      int nextAvg = currentAvg;

      if (type == 'in') {
        nextQty = currentQty + quantity;
        if (nextQty > 0) {
          nextAvg = (((currentQty * currentAvg) + (quantity * cost)) / nextQty).round();
        }
      } else if (type == 'out') {
        nextQty = (currentQty - quantity).clamp(0, double.infinity);
      } else if (type == 'adjust') {
        nextQty = (currentQty + quantity).clamp(0, double.infinity);
      } else if (type == 'inventory') {
        nextQty = quantity.clamp(0, double.infinity);
      }

      _db.raw.execute(
        'UPDATE products SET stock_qty = ?, avg_cost = ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
        [nextQty, nextAvg, now, productId],
      );
      _db.raw.execute(
        '''INSERT INTO stock_movements (id, product_id, type, quantity, unit_cost, reason, ref_type, user_id, created_at)
           VALUES (?, ?, ?, ?, ?, ?, 'adjustment', ?, ?)''',
        [_uuid.v4(), productId, type, quantity, cost, reason, userId, now],
      );
      _db.logAudit(
        userId: userId,
        action: 'stock_$type',
        entity: 'products',
        entityId: productId,
        before: {'stock_qty': currentQty},
        after: {'stock_qty': nextQty, 'reason': reason},
      );
    });
  }

  List<StockMovement> listStockMovements({String? productId, int limit = 50}) {
    final rows = productId == null
        ? _db.raw.select(
            '''SELECT sm.*, p.name AS product_name
               FROM stock_movements sm
               INNER JOIN products p ON p.id = sm.product_id
               ORDER BY sm.created_at DESC LIMIT ?''',
            [limit],
          )
        : _db.raw.select(
            '''SELECT sm.*, p.name AS product_name
               FROM stock_movements sm
               INNER JOIN products p ON p.id = sm.product_id
               WHERE sm.product_id = ?
               ORDER BY sm.created_at DESC LIMIT ?''',
            [productId, limit],
          );
    return [
      for (final r in rows)
        StockMovement(
          id: r['id'] as String,
          productId: r['product_id'] as String,
          productName: r['product_name'] as String,
          type: r['type'] as String,
          quantity: (r['quantity'] as num).toDouble(),
          unitCostMinor: (r['unit_cost'] as num?)?.toInt() ?? 0,
          reason: (r['reason'] as String?) ?? '',
          refType: r['ref_type'] as String?,
          refId: r['ref_id'] as String?,
          createdAt: DateTime.tryParse((r['created_at'] as String?) ?? '') ?? DateTime.now(),
        ),
    ];
  }

  // ===========================================================================
  // Clients & Fournisseurs
  // ===========================================================================
  List<Customer> listCustomers({String query = ''}) {
    final rows = _db.raw.select('''
      SELECT c.*, COALESCE((
        SELECT SUM(i.total - i.paid_total) FROM invoices i
        WHERE i.customer_id = c.id AND i.deleted_at IS NULL AND i.doc_type = 'invoice' AND i.status IN ('sent','partial')
      ), 0) AS balance_due
      FROM customers c
      WHERE c.deleted_at IS NULL
        AND (? = '' OR LOWER(c.name) LIKE ? OR LOWER(COALESCE(c.phone,'')) LIKE ?)
      ORDER BY c.name ASC
    ''', [query.trim(), '%${query.trim().toLowerCase()}%', '%${query.trim().toLowerCase()}%']);

    return [
      for (final r in rows)
        Customer(
          id: r['id'] as String,
          name: r['name'] as String,
          phone: (r['phone'] as String?) ?? '',
          email: (r['email'] as String?) ?? '',
          address: (r['address'] as String?) ?? '',
          taxId: (r['tax_id'] as String?) ?? '',
          balanceDueMinor: (r['balance_due'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  Customer saveCustomer(Customer c) {
    final now = DateTime.now().toUtc().toIso8601String();
    final id = c.id.isEmpty ? _uuid.v4() : c.id;
    _db.raw.execute(
      '''INSERT INTO customers (id, name, phone, email, address, tax_id, created_at, updated_at, sync_status)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending')
         ON CONFLICT(id) DO UPDATE SET
           name = excluded.name, phone = excluded.phone, email = excluded.email,
           address = excluded.address, tax_id = excluded.tax_id,
           updated_at = excluded.updated_at, sync_status = 'pending' ''',
      [id, c.name.trim(), c.phone.trim(), c.email.trim(), c.address.trim(), c.taxId.trim(), now, now],
    );
    _db.enqueueSync('customers', id, 'upsert', {'id': id, 'name': c.name});
    return Customer(
      id: id,
      name: c.name.trim(),
      phone: c.phone.trim(),
      email: c.email.trim(),
      address: c.address.trim(),
      taxId: c.taxId.trim(),
      balanceDueMinor: c.balanceDueMinor,
    );
  }

  List<Supplier> listSuppliers({String query = ''}) {
    final rows = _db.raw.select('''
      SELECT s.*, COALESCE((
        SELECT SUM(p.total) FROM purchases p WHERE p.supplier_id = s.id AND p.status = 'draft'
      ), 0) AS debt
      FROM suppliers s
      WHERE s.deleted_at IS NULL
        AND (? = '' OR LOWER(s.name) LIKE ?)
      ORDER BY s.name ASC
    ''', [query.trim(), '%${query.trim().toLowerCase()}%']);

    return [
      for (final r in rows)
        Supplier(
          id: r['id'] as String,
          name: r['name'] as String,
          phone: (r['phone'] as String?) ?? '',
          email: (r['email'] as String?) ?? '',
          address: (r['address'] as String?) ?? '',
          debtMinor: (r['debt'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  Supplier saveSupplier(Supplier s) {
    final now = DateTime.now().toUtc().toIso8601String();
    final id = s.id.isEmpty ? _uuid.v4() : s.id;
    _db.raw.execute(
      '''INSERT INTO suppliers (id, name, phone, email, address, created_at, updated_at, sync_status)
         VALUES (?, ?, ?, ?, ?, ?, ?, 'pending')
         ON CONFLICT(id) DO UPDATE SET
           name = excluded.name, phone = excluded.phone, email = excluded.email,
           address = excluded.address, updated_at = excluded.updated_at, sync_status = 'pending' ''',
      [id, s.name.trim(), s.phone.trim(), s.email.trim(), s.address.trim(), now, now],
    );
    return Supplier(
      id: id,
      name: s.name.trim(),
      phone: s.phone.trim(),
      email: s.email.trim(),
      address: s.address.trim(),
      debtMinor: s.debtMinor,
    );
  }

  // ===========================================================================
  // Facturation (Devis, Factures, BL, Avoirs) + Décrément stock atomique
  // ===========================================================================
  String nextDocumentNumber({String docType = 'invoice'}) {
    final company = getCompany();
    final prefix = switch (docType) {
      'quote' => 'DEV',
      'delivery' => 'BL',
      'credit_note' => 'AV',
      _ => company.invoicePrefix,
    };
    final year = DateTime.now().year;
    final row = _db.raw.select(
      'SELECT COUNT(*) AS cnt FROM invoices WHERE doc_type = ?',
      [docType],
    ).first;
    final seq = ((row['cnt'] as num?)?.toInt() ?? 0) + 1;
    return '$prefix-$year-${seq.toString().padLeft(4, '0')}';
  }

  List<Invoice> listInvoices({String? status, String? docType, String query = ''}) {
    final sql = StringBuffer('''
      SELECT i.*, c.name AS customer_name
      FROM invoices i
      LEFT JOIN customers c ON c.id = i.customer_id
      WHERE i.deleted_at IS NULL
    ''');
    final args = <Object?>[];

    if (docType != null && docType.isNotEmpty) {
      sql.write(' AND i.doc_type = ?');
      args.add(docType);
    }
    if (status != null && status.isNotEmpty) {
      sql.write(' AND i.status = ?');
      args.add(status);
    }
    if (query.trim().isNotEmpty) {
      final like = '%${query.trim().toLowerCase()}%';
      sql.write(' AND (LOWER(i.number) LIKE ? OR LOWER(COALESCE(c.name, \'\')) LIKE ?)');
      args.addAll([like, like]);
    }
    sql.write(' ORDER BY i.issue_date DESC, i.created_at DESC');

    final rows = _db.raw.select(sql.toString(), args);
    return [
      for (final r in rows)
        _mapInvoice(r, _loadInvoiceLines(r['id'] as String)),
    ];
  }

  Invoice? getInvoiceById(String id) {
    final rows = _db.raw.select(
      '''SELECT i.*, c.name AS customer_name
         FROM invoices i LEFT JOIN customers c ON c.id = i.customer_id
         WHERE i.id = ? AND i.deleted_at IS NULL''',
      [id],
    );
    if (rows.isEmpty) return null;
    return _mapInvoice(rows.first, _loadInvoiceLines(id));
  }

  List<InvoiceLine> _loadInvoiceLines(String invoiceId) {
    final rows = _db.raw.select(
      'SELECT * FROM invoice_items WHERE invoice_id = ?',
      [invoiceId],
    );
    return [
      for (final r in rows)
        InvoiceLine(
          id: r['id'] as String,
          productId: r['product_id'] as String?,
          description: r['description'] as String,
          quantity: (r['quantity'] as num).toDouble(),
          unitPriceMinor: (r['unit_price'] as num).toInt(),
          discountMinor: (r['discount'] as num?)?.toInt() ?? 0,
          taxRate: (r['tax_rate'] as num?)?.toDouble() ?? 0,
        ),
    ];
  }

  Invoice _mapInvoice(Map<String, Object?> r, List<InvoiceLine> lines) {
    return Invoice(
      id: r['id'] as String,
      number: r['number'] as String,
      docType: (r['doc_type'] as String?) ?? 'invoice',
      customerId: r['customer_id'] as String?,
      customerName: r['customer_name'] as String?,
      issueDate: DateTime.tryParse((r['issue_date'] as String?) ?? '') ?? DateTime.now(),
      dueDate: r['due_date'] == null ? null : DateTime.tryParse(r['due_date'] as String),
      status: (r['status'] as String?) ?? 'draft',
      subtotalMinor: (r['subtotal'] as num?)?.toInt() ?? 0,
      discountMinor: (r['discount'] as num?)?.toInt() ?? 0,
      taxTotalMinor: (r['tax_total'] as num?)?.toInt() ?? 0,
      totalMinor: (r['total'] as num?)?.toInt() ?? 0,
      paidTotalMinor: (r['paid_total'] as num?)?.toInt() ?? 0,
      currency: (r['currency'] as String?) ?? 'CDF',
      notes: (r['notes'] as String?) ?? '',
      lines: lines,
    );
  }

  /// Crée une facture (brouillon ou directement validée avec décrément atomique du stock).
  Invoice createInvoice({
    required String docType,
    String? customerId,
    required DateTime issueDate,
    DateTime? dueDate,
    required List<InvoiceLine> lines,
    int globalDiscountMinor = 0,
    required String currency,
    String notes = '',
    bool validateNow = true,
    String? userId,
  }) {
    if (lines.isEmpty) {
      throw ArgumentError('Ajoutez au moins une ligne à la facture.');
    }

    final subtotal = lines.fold<int>(0, (acc, l) => acc + l.netBeforeTaxMinor);
    final taxTotal = lines.fold<int>(0, (acc, l) => acc + l.taxMinor);
    final total = (subtotal - globalDiscountMinor + taxTotal).clamp(0, 1 << 60);
    final invId = _uuid.v4();
    final number = nextDocumentNumber(docType: docType);
    final now = DateTime.now().toUtc().toIso8601String();
    final initialStatus = validateNow ? 'sent' : 'draft';

    _db.runInTransaction(() {
      _db.raw.execute(
        '''INSERT INTO invoices (
             id, number, doc_type, customer_id, issue_date, due_date, status,
             subtotal, discount, tax_total, total, paid_total, currency, notes,
             user_id, created_at, updated_at, sync_status
           ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, ?, ?, 'pending')''',
        [
          invId,
          number,
          docType,
          customerId,
          issueDate.toUtc().toIso8601String(),
          dueDate?.toUtc().toIso8601String(),
          initialStatus,
          subtotal,
          globalDiscountMinor,
          taxTotal,
          total,
          currency,
          notes,
          userId,
          now,
          now,
        ],
      );

      for (final line in lines) {
        _db.raw.execute(
          '''INSERT INTO invoice_items (id, invoice_id, product_id, description, quantity, unit_price, discount, tax_rate, line_total)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)''',
          [
            line.id.isEmpty ? _uuid.v4() : line.id,
            invId,
            line.productId,
            line.description,
            line.quantity,
            line.unitPriceMinor,
            line.discountMinor,
            line.taxRate,
            line.lineTotalMinor,
          ],
        );
      }

      if (validateNow && (docType == 'invoice' || docType == 'delivery')) {
        _decrementStockForLines(invId, number, lines, userId, now);
      }

      _db.enqueueSync('invoices', invId, 'upsert', {'id': invId, 'number': number, 'total': total});
      _db.logAudit(
        userId: userId,
        action: validateNow ? 'validate_invoice' : 'create_invoice_draft',
        entity: 'invoices',
        entityId: invId,
        after: {'number': number, 'total': total, 'status': initialStatus},
      );
    });

    return getInvoiceById(invId)!;
  }

  void validateDraftInvoice(String invoiceId, {String? userId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.runInTransaction(() {
      final inv = getInvoiceById(invoiceId);
      if (inv == null) throw StateError('Facture introuvable');
      if (inv.status != 'draft') return;
      _markSent(inv, userId, now);
    });
  }

  /// Passe un brouillon à « envoyée » et sort les articles du stock (à appeler dans une transaction).
  void _markSent(Invoice inv, String? userId, String now) {
    _db.raw.execute(
      'UPDATE invoices SET status = \'sent\', updated_at = ?, sync_status = \'pending\' WHERE id = ?',
      [now, inv.id],
    );
    if (inv.docType == 'invoice' || inv.docType == 'delivery') {
      _decrementStockForLines(inv.id, inv.number, inv.lines, userId, now);
    }
    _db.logAudit(
      userId: userId,
      action: 'validate_invoice',
      entity: 'invoices',
      entityId: inv.id,
      before: {'status': 'draft'},
      after: {'status': 'sent'},
    );
  }

  void _decrementStockForLines(
    String invoiceId,
    String invoiceNumber,
    List<InvoiceLine> lines,
    String? userId,
    String nowIso,
  ) {
    for (final line in lines) {
      if (line.productId == null) continue;
      final prodRows = _db.raw.select(
        'SELECT is_service, stock_qty, avg_cost FROM products WHERE id = ?',
        [line.productId],
      );
      if (prodRows.isEmpty) continue;
      if (((prodRows.first['is_service'] as int?) ?? 0) == 1) continue;

      final currentQty = (prodRows.first['stock_qty'] as num).toDouble();
      final nextQty = (currentQty - line.quantity).clamp(0, double.infinity);
      final unitCost = (prodRows.first['avg_cost'] as num?)?.toInt() ?? 0;

      _db.raw.execute(
        'UPDATE products SET stock_qty = ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
        [nextQty, nowIso, line.productId],
      );
      _db.raw.execute(
        '''INSERT INTO stock_movements (id, product_id, type, quantity, unit_cost, reason, ref_type, ref_id, user_id, created_at)
           VALUES (?, ?, 'out', ?, ?, ?, 'invoice', ?, ?, ?)''',
        [_uuid.v4(), line.productId, line.quantity, unitCost, 'Facture $invoiceNumber', invoiceId, userId, nowIso],
      );
    }
  }

  void _restockForLines(Invoice inv, String? userId, String nowIso) {
    for (final line in inv.lines) {
      if (line.productId == null) continue;
      final prodRows = _db.raw.select('SELECT is_service, avg_cost FROM products WHERE id = ?', [line.productId]);
      if (prodRows.isEmpty || ((prodRows.first['is_service'] as int?) ?? 0) == 1) continue;
      final unitCost = (prodRows.first['avg_cost'] as num?)?.toInt() ?? 0;
      _db.raw.execute(
        'UPDATE products SET stock_qty = stock_qty + ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
        [line.quantity, nowIso, line.productId],
      );
      _db.raw.execute(
        '''INSERT INTO stock_movements (id, product_id, type, quantity, unit_cost, reason, ref_type, ref_id, user_id, created_at)
           VALUES (?, ?, 'in', ?, ?, ?, 'invoice', ?, ?, ?)''',
        [_uuid.v4(), line.productId, line.quantity, unitCost, 'Annulation ${inv.number}', inv.id, userId, nowIso],
      );
    }
  }

  /// Enregistre un paiement sur une facture et met à jour le compte de trésorerie atomiquement.
  void recordInvoicePayment({
    required String invoiceId,
    required String accountId,
    required int amountMinor,
    required String method,
    String reference = '',
    String? userId,
  }) {
    if (amountMinor <= 0) throw ArgumentError('Le montant du paiement doit être positif.');
    final now = DateTime.now().toUtc().toIso8601String();

    _db.runInTransaction(() {
      var inv = getInvoiceById(invoiceId);
      if (inv == null) throw StateError('Facture introuvable');
      if (inv.status == 'cancelled') throw StateError('Impossible d\'encaisser une facture annulée.');
      if (inv.docType != 'invoice') {
        throw StateError('Seules les factures peuvent être encaissées (convertissez d\'abord le devis en facture).');
      }
      final remaining = inv.totalMinor - inv.paidTotalMinor;
      if (amountMinor > remaining) {
        throw ArgumentError('Le montant dépasse le reste à payer (${Money.formatMinor(remaining, inv.currency)}).');
      }
      // Encaisser un brouillon le valide d'abord : sinon le stock ne serait jamais décrémenté.
      if (inv.status == 'draft') {
        _markSent(inv, userId, now);
        inv = getInvoiceById(invoiceId)!;
      }

      final nextPaid = inv.paidTotalMinor + amountMinor;
      final nextStatus = nextPaid >= inv.totalMinor ? 'paid' : 'partial';

      _db.raw.execute(
        '''INSERT INTO payments (id, invoice_id, account_id, amount, method, paid_at, reference, created_at, sync_status)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'pending')''',
        [_uuid.v4(), invoiceId, accountId, amountMinor, method, now, reference, now],
      );
      _db.raw.execute(
        'UPDATE invoices SET paid_total = ?, status = ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
        [nextPaid, nextStatus, now, invoiceId],
      );
      _db.raw.execute(
        'UPDATE accounts SET balance = balance + ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
        [amountMinor, now, accountId],
      );
      _db.logAudit(
        userId: userId,
        action: 'record_payment',
        entity: 'invoices',
        entityId: invoiceId,
        before: {'paid_total': inv.paidTotalMinor, 'status': inv.status},
        after: {'paid_total': nextPaid, 'status': nextStatus, 'amount': amountMinor},
      );
    });
  }

  void cancelInvoice(String invoiceId, {String? userId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.runInTransaction(() {
      final inv = getInvoiceById(invoiceId);
      if (inv == null || inv.status == 'cancelled') return;
      if (inv.paidTotalMinor > 0) {
        throw StateError('Cette facture a déjà été encaissée : enregistrez un remboursement avant de l\'annuler.');
      }
      _db.raw.execute(
        'UPDATE invoices SET status = \'cancelled\', updated_at = ?, sync_status = \'pending\' WHERE id = ?',
        [now, invoiceId],
      );
      // Une facture validée avait sorti ses articles du stock : on les y remet.
      if (inv.status != 'draft' && (inv.docType == 'invoice' || inv.docType == 'delivery')) {
        _restockForLines(inv, userId, now);
      }
      _db.logAudit(
        userId: userId,
        action: 'cancel_invoice',
        entity: 'invoices',
        entityId: invoiceId,
        before: {'status': inv.status},
        after: {'status': 'cancelled'},
      );
    });
  }

  // ===========================================================================
  // Dépenses
  // ===========================================================================
  List<ExpenseRecord> listExpenses({String? categoryId}) {
    final sql = StringBuffer('''
      SELECT e.*, c.name AS category_name, s.name AS supplier_name
      FROM expenses e
      LEFT JOIN categories c ON c.id = e.category_id
      LEFT JOIN suppliers s ON s.id = e.supplier_id
      WHERE e.deleted_at IS NULL
    ''');
    final args = <Object?>[];
    if (categoryId != null && categoryId.isNotEmpty) {
      sql.write(' AND e.category_id = ?');
      args.add(categoryId);
    }
    sql.write(' ORDER BY e.date DESC, e.created_at DESC');

    final rows = _db.raw.select(sql.toString(), args);
    return [
      for (final r in rows)
        ExpenseRecord(
          id: r['id'] as String,
          date: DateTime.tryParse((r['date'] as String?) ?? '') ?? DateTime.now(),
          amountMinor: (r['amount'] as num).toInt(),
          categoryId: r['category_id'] as String?,
          categoryName: r['category_name'] as String?,
          supplierId: r['supplier_id'] as String?,
          supplierName: r['supplier_name'] as String?,
          accountId: r['account_id'] as String?,
          method: (r['method'] as String?) ?? 'Espèces',
          receiptPath: r['receipt_path'] as String?,
          note: (r['note'] as String?) ?? '',
          recurringRule: r['recurring_rule'] as String?,
        ),
    ];
  }

  void createExpense({
    required DateTime date,
    required int amountMinor,
    String? categoryId,
    String? supplierId,
    String? accountId,
    String method = 'Espèces',
    String? receiptPath,
    String note = '',
    String? recurringRule,
    String? userId,
  }) {
    if (amountMinor <= 0) throw ArgumentError('Montant de dépense invalide');
    final now = DateTime.now().toUtc().toIso8601String();
    final id = _uuid.v4();
    _db.runInTransaction(() {
      _db.raw.execute(
        '''INSERT INTO expenses (id, date, amount, category_id, supplier_id, account_id, method, receipt_path, note, recurring_rule, created_at, updated_at, sync_status)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending')''',
        [
          id,
          date.toUtc().toIso8601String(),
          amountMinor,
          categoryId,
          supplierId,
          accountId,
          method,
          receiptPath,
          note,
          recurringRule,
          now,
          now,
        ],
      );
      if (accountId != null && accountId.isNotEmpty) {
        _db.raw.execute(
          'UPDATE accounts SET balance = balance - ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
          [amountMinor, now, accountId],
        );
      }
      _db.enqueueSync('expenses', id, 'upsert', {'id': id, 'amount': amountMinor});
      _db.logAudit(
        userId: userId,
        action: 'create_expense',
        entity: 'expenses',
        entityId: id,
        after: {'amount': amountMinor, 'note': note},
      );
    });
  }

  void deleteExpense(String id, {String? userId}) {
    final now = DateTime.now().toUtc().toIso8601String();
    _db.runInTransaction(() {
      final rows = _db.raw.select('SELECT amount, account_id, deleted_at FROM expenses WHERE id = ?', [id]);
      if (rows.isEmpty || rows.first['deleted_at'] != null) return;
      final amount = (rows.first['amount'] as num).toInt();
      final accountId = rows.first['account_id'] as String?;
      _db.raw.execute(
        'UPDATE expenses SET deleted_at = ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
        [now, now, id],
      );
      // La dépense avait débité ce compte : on le recrédite.
      if (accountId != null && accountId.isNotEmpty) {
        _db.raw.execute(
          'UPDATE accounts SET balance = balance + ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
          [amount, now, accountId],
        );
      }
      _db.logAudit(
        userId: userId,
        action: 'delete_expense',
        entity: 'expenses',
        entityId: id,
        before: {'amount': amount, 'account_id': accountId},
      );
    });
  }

  // ===========================================================================
  // Achats / Approvisionnements (alimentent le stock + CMP)
  // ===========================================================================
  List<PurchaseOrder> listPurchases() {
    final rows = _db.raw.select('''
      SELECT p.*, s.name AS supplier_name
      FROM purchases p
      LEFT JOIN suppliers s ON s.id = p.supplier_id
      ORDER BY p.date DESC, p.created_at DESC
    ''');
    return [
      for (final r in rows)
        PurchaseOrder(
          id: r['id'] as String,
          number: (r['number'] as String?) ?? 'ACH-${(r['id'] as String).substring(0, 6)}',
          supplierId: r['supplier_id'] as String?,
          supplierName: r['supplier_name'] as String?,
          date: DateTime.tryParse((r['date'] as String?) ?? '') ?? DateTime.now(),
          totalMinor: (r['total'] as num?)?.toInt() ?? 0,
          status: (r['status'] as String?) ?? 'received',
          notes: (r['notes'] as String?) ?? '',
        ),
    ];
  }

  void createAndReceivePurchase({
    String? supplierId,
    required DateTime date,
    required List<PurchaseLine> lines,
    String? accountId,
    String notes = '',
    String? userId,
  }) {
    if (lines.isEmpty) throw ArgumentError('Ajoutez au moins un produit à l\'achat');
    final now = DateTime.now().toUtc().toIso8601String();
    final id = _uuid.v4();
    final total = lines.fold<int>(0, (acc, l) => acc + l.lineTotalMinor);
    final seq = ((_db.raw.select('SELECT COUNT(*) AS c FROM purchases').first['c'] as num?)?.toInt() ?? 0) + 1;
    final number = 'ACH-${DateTime.now().year}-${seq.toString().padLeft(4, '0')}';

    _db.runInTransaction(() {
      _db.raw.execute(
        '''INSERT INTO purchases (id, number, supplier_id, date, total, status, notes, created_at, sync_status)
           VALUES (?, ?, ?, ?, ?, 'received', ?, ?, 'pending')''',
        [id, number, supplierId, date.toUtc().toIso8601String(), total, notes, now],
      );

      for (final line in lines) {
        _db.raw.execute(
          '''INSERT INTO purchase_items (id, purchase_id, product_id, description, quantity, unit_cost)
             VALUES (?, ?, ?, ?, ?, ?)''',
          [_uuid.v4(), id, line.productId, line.description, line.quantity, line.unitCostMinor],
        );

        final pRows = _db.raw.select('SELECT stock_qty, avg_cost FROM products WHERE id = ?', [line.productId]);
        if (pRows.isNotEmpty) {
          final oldQty = (pRows.first['stock_qty'] as num).toDouble();
          final oldAvg = (pRows.first['avg_cost'] as num?)?.toInt() ?? 0;
          final nextQty = oldQty + line.quantity;
          final nextAvg = nextQty > 0
              ? (((oldQty * oldAvg) + (line.quantity * line.unitCostMinor)) / nextQty).round()
              : line.unitCostMinor;

          _db.raw.execute(
            '''UPDATE products SET stock_qty = ?, avg_cost = ?, purchase_price = ?, updated_at = ?, sync_status = 'pending'
               WHERE id = ?''',
            [nextQty, nextAvg, line.unitCostMinor, now, line.productId],
          );
          _db.raw.execute(
            '''INSERT INTO stock_movements (id, product_id, type, quantity, unit_cost, reason, ref_type, ref_id, user_id, created_at)
               VALUES (?, ?, 'in', ?, ?, ?, 'purchase', ?, ?, ?)''',
            [_uuid.v4(), line.productId, line.quantity, line.unitCostMinor, 'Achat $number', id, userId, now],
          );
        }
      }

      if (accountId != null && accountId.isNotEmpty) {
        _db.raw.execute(
          'UPDATE accounts SET balance = balance - ?, updated_at = ?, sync_status = \'pending\' WHERE id = ?',
          [total, now, accountId],
        );
      }

      _db.logAudit(
        userId: userId,
        action: 'receive_purchase',
        entity: 'purchases',
        entityId: id,
        after: {'number': number, 'total': total},
      );
    });
  }

  // ===========================================================================
  // Trésorerie & Paiements
  // ===========================================================================
  List<TreasuryAccount> listAccounts() {
    final rows = _db.raw.select('SELECT * FROM accounts ORDER BY name ASC');
    return [
      for (final r in rows)
        TreasuryAccount(
          id: r['id'] as String,
          name: r['name'] as String,
          type: (r['type'] as String?) ?? 'cash',
          balanceMinor: (r['balance'] as num?)?.toInt() ?? 0,
          currency: (r['currency'] as String?) ?? 'CDF',
        ),
    ];
  }

  void transferBetweenAccounts({
    required String fromAccountId,
    required String toAccountId,
    required int amountMinor,
    String? userId,
  }) {
    if (fromAccountId == toAccountId) throw ArgumentError('Sélectionnez deux comptes différents');
    if (amountMinor <= 0) throw ArgumentError('Montant invalide');
    final now = DateTime.now().toUtc().toIso8601String();
    _db.runInTransaction(() {
      final from = _db.raw.select('SELECT balance, currency FROM accounts WHERE id = ?', [fromAccountId]);
      final to = _db.raw.select('SELECT currency FROM accounts WHERE id = ?', [toAccountId]);
      if (from.isEmpty || to.isEmpty) throw StateError('Compte introuvable');
      if (from.first['currency'] != to.first['currency']) {
        throw ArgumentError('Les deux comptes doivent être dans la même devise.');
      }
      if ((from.first['balance'] as num) < amountMinor) {
        throw ArgumentError('Solde insuffisant sur le compte de départ.');
      }
      _db.raw.execute('UPDATE accounts SET balance = balance - ?, updated_at = ? WHERE id = ?', [amountMinor, now, fromAccountId]);
      _db.raw.execute('UPDATE accounts SET balance = balance + ?, updated_at = ? WHERE id = ?', [amountMinor, now, toAccountId]);
      _db.logAudit(
        userId: userId,
        action: 'treasury_transfer',
        entity: 'accounts',
        entityId: fromAccountId,
        after: {'to': toAccountId, 'amount': amountMinor},
      );
    });
  }

  List<PaymentRecord> listPayments({int limit = 50}) {
    final rows = _db.raw.select('''
      SELECT p.*, i.number AS invoice_number, a.name AS account_name
      FROM payments p
      LEFT JOIN invoices i ON i.id = p.invoice_id
      LEFT JOIN accounts a ON a.id = p.account_id
      ORDER BY p.paid_at DESC LIMIT ?
    ''', [limit]);
    return [
      for (final r in rows)
        PaymentRecord(
          id: r['id'] as String,
          invoiceId: r['invoice_id'] as String?,
          invoiceNumber: r['invoice_number'] as String?,
          accountId: r['account_id'] as String?,
          accountName: r['account_name'] as String?,
          amountMinor: (r['amount'] as num).toInt(),
          method: (r['method'] as String?) ?? '',
          paidAt: DateTime.tryParse((r['paid_at'] as String?) ?? '') ?? DateTime.now(),
          reference: (r['reference'] as String?) ?? '',
        ),
    ];
  }

  List<AuditLogEntry> listAuditLogs({int limit = 50}) {
    final rows = _db.raw.select('SELECT * FROM audit_log ORDER BY created_at DESC LIMIT ?', [limit]);
    return [
      for (final r in rows)
        AuditLogEntry(
          id: r['id'] as String,
          userId: r['user_id'] as String?,
          action: r['action'] as String,
          entity: r['entity'] as String,
          entityId: r['entity_id'] as String?,
          beforeJson: r['before_json'] as String?,
          afterJson: r['after_json'] as String?,
          createdAt: DateTime.tryParse((r['created_at'] as String?) ?? '') ?? DateTime.now(),
        ),
    ];
  }

  int pendingSyncCount() {
    final row = _db.raw.select('SELECT COUNT(*) AS cnt FROM sync_queue').first;
    return (row['cnt'] as num?)?.toInt() ?? 0;
  }

  void markSyncCompleted() {
    _db.raw.execute('DELETE FROM sync_queue');
  }

  String exportSummaryCsv() {
    final invoices = listInvoices();
    final buf = StringBuffer('Numero;Type;Client;Date;Statut;Total;Paye;Devise\n');
    for (final inv in invoices) {
      buf.writeln(
        '${inv.number};${inv.docType};${inv.customerName ?? 'Client comptoir'};'
        '${inv.issueDate.toIso8601String().substring(0, 10)};${inv.status};'
        '${inv.totalMinor};${inv.paidTotalMinor};${inv.currency}',
      );
    }
    return buf.toString();
  }

  String exportFullJsonBackup() {
    final payload = {
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'company': _db.raw.select('SELECT * FROM company'),
      'categories': _db.raw.select('SELECT * FROM categories'),
      'customers': _db.raw.select('SELECT * FROM customers'),
      'suppliers': _db.raw.select('SELECT * FROM suppliers'),
      'products': _db.raw.select('SELECT * FROM products'),
      'invoices': _db.raw.select('SELECT * FROM invoices'),
      'invoice_items': _db.raw.select('SELECT * FROM invoice_items'),
      'expenses': _db.raw.select('SELECT * FROM expenses'),
      'accounts': _db.raw.select('SELECT * FROM accounts'),
      'payments': _db.raw.select('SELECT * FROM payments'),
    };
    return jsonEncode(payload);
  }
}
