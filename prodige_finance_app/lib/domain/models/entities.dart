class CompanyInfo {
  const CompanyInfo({
    required this.id,
    required this.name,
    this.address = '',
    this.phone = '',
    this.email = '',
    this.taxId = '',
    this.currency = 'CDF',
    this.logoPath,
    this.invoicePrefix = 'FAC',
    this.defaultTaxRate = 16.0,
    this.sector = 'Commerce général',
  });

  final String id;
  final String name;
  final String address;
  final String phone;
  final String email;
  final String taxId;
  final String currency;
  final String? logoPath;
  final String invoicePrefix;
  final double defaultTaxRate;
  final String sector;

  CompanyInfo copyWith({
    String? name,
    String? address,
    String? phone,
    String? email,
    String? taxId,
    String? currency,
    String? logoPath,
    String? invoicePrefix,
    double? defaultTaxRate,
    String? sector,
  }) {
    return CompanyInfo(
      id: id,
      name: name ?? this.name,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      taxId: taxId ?? this.taxId,
      currency: currency ?? this.currency,
      logoPath: logoPath ?? this.logoPath,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      defaultTaxRate: defaultTaxRate ?? this.defaultTaxRate,
      sector: sector ?? this.sector,
    );
  }
}

enum AppRole {
  owner('owner', 'Propriétaire'),
  accountant('accountant', 'Comptable'),
  seller('seller', 'Vendeur'),
  viewer('viewer', 'Lecteur');

  const AppRole(this.code, this.label);
  final String code;
  final String label;

  static AppRole fromCode(String? code) =>
      AppRole.values.firstWhere((r) => r.code == code, orElse: () => AppRole.owner);

  bool get canManageSettings => this == owner;
  bool get canWriteAccounting => this == owner || this == accountant;
  bool get canSell => this == owner || this == accountant || this == seller;
  bool get canAdjustStock => this == owner || this == accountant;
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.active = true,
  });

  final String id;
  final String name;
  final String email;
  final AppRole role;
  final bool active;
}

class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.name,
    required this.type,
    this.budgetLimitMinor = 0,
  });

  final String id;
  final String name;
  final String type; // 'product' | 'expense'
  final int budgetLimitMinor;
}

class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.address = '',
    this.taxId = '',
    this.balanceDueMinor = 0,
  });

  final String id;
  final String name;
  final String phone;
  final String email;
  final String address;
  final String taxId;
  final int balanceDueMinor;
}

class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.address = '',
    this.debtMinor = 0,
  });

  final String id;
  final String name;
  final String phone;
  final String email;
  final String address;
  final int debtMinor;
}

class Product {
  const Product({
    required this.id,
    required this.name,
    this.sku = '',
    this.barcode = '',
    this.categoryId,
    this.categoryName,
    this.supplierId,
    this.unit = 'pièce',
    required this.purchasePriceMinor,
    required this.salePriceMinor,
    this.taxRate = 0,
    required this.stockQty,
    this.alertQty = 5,
    this.avgCostMinor = 0,
    this.photoPath,
    this.isService = false,
  });

  final String id;
  final String name;
  final String sku;
  final String barcode;
  final String? categoryId;
  final String? categoryName;
  final String? supplierId;
  final String unit;
  final int purchasePriceMinor;
  final int salePriceMinor;
  final double taxRate;
  final double stockQty;
  final double alertQty;
  final int avgCostMinor;
  final String? photoPath;
  final bool isService;

  bool get isLowStock => !isService && stockQty <= alertQty;
  int get stockValuationMinor => isService ? 0 : (stockQty * (avgCostMinor > 0 ? avgCostMinor : purchasePriceMinor)).round();
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.productId,
    required this.productName,
    required this.type,
    required this.quantity,
    required this.unitCostMinor,
    this.reason = '',
    this.refType,
    this.refId,
    required this.createdAt,
  });

  final String id;
  final String productId;
  final String productName;
  final String type; // in | out | adjust | inventory
  final double quantity;
  final int unitCostMinor;
  final String reason;
  final String? refType;
  final String? refId;
  final DateTime createdAt;
}

class InvoiceLine {
  const InvoiceLine({
    required this.id,
    this.productId,
    required this.description,
    required this.quantity,
    required this.unitPriceMinor,
    this.discountMinor = 0,
    this.taxRate = 0,
  });

  final String id;
  final String? productId;
  final String description;
  final double quantity;
  final int unitPriceMinor;
  final int discountMinor;
  final double taxRate;

  int get netBeforeTaxMinor {
    final gross = (quantity * unitPriceMinor).round();
    return (gross - discountMinor).clamp(0, gross);
  }

  int get taxMinor => (netBeforeTaxMinor * (taxRate / 100.0)).round();

  int get lineTotalMinor => netBeforeTaxMinor + taxMinor;
}

class Invoice {
  const Invoice({
    required this.id,
    required this.number,
    required this.docType,
    this.customerId,
    this.customerName,
    required this.issueDate,
    this.dueDate,
    required this.status,
    required this.subtotalMinor,
    required this.discountMinor,
    required this.taxTotalMinor,
    required this.totalMinor,
    required this.paidTotalMinor,
    required this.currency,
    this.notes = '',
    this.lines = const [],
  });

  final String id;
  final String number;
  final String docType; // invoice | quote | delivery | credit_note
  final String? customerId;
  final String? customerName;
  final DateTime issueDate;
  final DateTime? dueDate;
  final String status; // draft | sent | partial | paid | cancelled
  final int subtotalMinor;
  final int discountMinor;
  final int taxTotalMinor;
  final int totalMinor;
  final int paidTotalMinor;
  final String currency;
  final String notes;
  final List<InvoiceLine> lines;

  int get balanceDueMinor => (totalMinor - paidTotalMinor).clamp(0, totalMinor);

  bool get isOverdue =>
      dueDate != null &&
      dueDate!.isBefore(DateTime.now()) &&
      status != 'paid' &&
      status != 'cancelled' &&
      status != 'draft';
}

class TreasuryAccount {
  const TreasuryAccount({
    required this.id,
    required this.name,
    required this.type,
    required this.balanceMinor,
    required this.currency,
  });

  final String id;
  final String name;
  final String type; // cash | bank | mobile
  final int balanceMinor;
  final String currency;
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    this.invoiceId,
    this.invoiceNumber,
    this.accountId,
    this.accountName,
    required this.amountMinor,
    required this.method,
    required this.paidAt,
    this.reference = '',
  });

  final String id;
  final String? invoiceId;
  final String? invoiceNumber;
  final String? accountId;
  final String? accountName;
  final int amountMinor;
  final String method;
  final DateTime paidAt;
  final String reference;
}

class ExpenseRecord {
  const ExpenseRecord({
    required this.id,
    required this.date,
    required this.amountMinor,
    this.categoryId,
    this.categoryName,
    this.supplierId,
    this.supplierName,
    this.accountId,
    this.method = 'Espèces',
    this.receiptPath,
    this.note = '',
    this.recurringRule,
  });

  final String id;
  final DateTime date;
  final int amountMinor;
  final String? categoryId;
  final String? categoryName;
  final String? supplierId;
  final String? supplierName;
  final String? accountId;
  final String method;
  final String? receiptPath;
  final String note;
  final String? recurringRule;
}

class PurchaseLine {
  const PurchaseLine({
    required this.id,
    required this.productId,
    required this.description,
    required this.quantity,
    required this.unitCostMinor,
  });

  final String id;
  final String productId;
  final String description;
  final double quantity;
  final int unitCostMinor;

  int get lineTotalMinor => (quantity * unitCostMinor).round();
}

class PurchaseOrder {
  const PurchaseOrder({
    required this.id,
    required this.number,
    this.supplierId,
    this.supplierName,
    required this.date,
    required this.totalMinor,
    required this.status,
    this.notes = '',
    this.lines = const [],
  });

  final String id;
  final String number;
  final String? supplierId;
  final String? supplierName;
  final DateTime date;
  final int totalMinor;
  final String status;
  final String notes;
  final List<PurchaseLine> lines;
}

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    this.userId,
    required this.action,
    required this.entity,
    this.entityId,
    this.beforeJson,
    this.afterJson,
    required this.createdAt,
  });

  final String id;
  final String? userId;
  final String action;
  final String entity;
  final String? entityId;
  final String? beforeJson;
  final String? afterJson;
  final DateTime createdAt;
}

class DashboardSummary {
  const DashboardSummary({
    required this.revenueMinor,
    required this.expensesMinor,
    required this.netProfitMinor,
    this.costOfGoodsMinor = 0,
    required this.receivablesMinor,
    required this.payablesMinor,
    required this.stockValueMinor,
    required this.stockFillRate,
    required this.lowStockCount,
    required this.overdueInvoicesCount,
    required this.monthlySales,
    required this.expenseBreakdown,
    required this.topProducts,
  });

  final int revenueMinor;
  final int expensesMinor;
  final int netProfitMinor;

  /// Coût d'achat des marchandises vendues (CMP au moment de la vente).
  final int costOfGoodsMinor;
  final int receivablesMinor;
  final int payablesMinor;
  final int stockValueMinor;
  final double stockFillRate; // 0.0 -> 1.0
  final int lowStockCount;
  final int overdueInvoicesCount;
  final List<({String label, int revenueMinor, int expenseMinor})> monthlySales;
  final List<({String category, int amountMinor})> expenseBreakdown;
  final List<({String name, double qtySold, int totalMinor})> topProducts;
}
