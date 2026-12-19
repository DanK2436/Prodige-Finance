import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prodige_finance_app/core/security/license_verifier.dart';
import 'package:prodige_finance_app/core/security/pin_service.dart';
import 'package:prodige_finance_app/core/theme/app_theme.dart';
import 'package:prodige_finance_app/core/utils/money.dart';
import 'package:prodige_finance_app/core/widgets/brand_widgets.dart';
import 'package:prodige_finance_app/data/local/app_database.dart';
import 'package:prodige_finance_app/data/repositories/finance_repository.dart';
import 'package:prodige_finance_app/domain/models/entities.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr_FR');
  });

  group('Money formatter & minor units', () {
    test('formats CDF with no decimals and FC symbol', () {
      expect(Money.format(2500000, 'CDF'), '2\u202F500\u202F000\u00A0FC');
      expect(Money.toMinor(12500, 'CDF'), 12500);
      expect(Money.fromMinor(12500, 'CDF'), 12500);
    });

    test('converts USD minor cents correctly', () {
      expect(Money.toMinor(12.50, 'USD'), 1250);
      expect(Money.fromMinor(1250, 'USD'), 12.5);
    });
  });

  group('PinService & Lockout', () {
    test('hashes and verifies PIN with PBKDF2-HMAC-SHA256', () {
      final hash = PinService.hashPin('2580', iterations: 10000);
      expect(hash.startsWith('pbkdf2_sha256\$10000\$'), isTrue);
      expect(PinService.verifyPin('2580', hash), isTrue);
      expect(PinService.verifyPin('1111', hash), isFalse);
    });

    test('locks out for 30s after 5 failures and 60s after 10', () {
      final t0 = DateTime.utc(2026, 12, 9, 8, 0, 0);
      var state = const PinLockoutState();
      for (var i = 0; i < 5; i++) {
        state = state.registerFailure(t0);
      }
      expect(state.isLocked(t0.add(const Duration(seconds: 10))), isTrue);
      expect(state.remainingLock(t0).inSeconds, 30);

      for (var i = 0; i < 5; i++) {
        state = state.registerFailure(t0);
      }
      expect(state.remainingLock(t0).inSeconds, 60);
    });
  });

  group('LicenseEvaluator', () {
    test('detects grace period, expiration and clock rollback', () {
      final now = DateTime.utc(2026, 12, 9);
      final grace = LicenseEvaluator.evaluate(
        planId: 'monthly',
        planName: 'Mensuel',
        rawStatus: 'active',
        expiresAt: now.subtract(const Duration(days: 2)),
        maxDevices: 2,
        lastVerifiedAt: now.subtract(const Duration(days: 1)),
        lastKnownUtc: now.subtract(const Duration(hours: 1)),
        now: now,
      );
      expect(grace.status, LicenseStatus.grace);
      expect(grace.canReadAndExport, isTrue);
      expect(grace.canWrite, isFalse);

      final tampered = LicenseEvaluator.evaluate(
        planId: 'monthly',
        planName: 'Mensuel',
        rawStatus: 'active',
        expiresAt: now.add(const Duration(days: 20)),
        maxDevices: 2,
        lastVerifiedAt: now,
        lastKnownUtc: now.add(const Duration(hours: 2)),
        now: now,
      );
      expect(tampered.status, LicenseStatus.clockTampered);
      expect(tampered.needsRenewal, isTrue);
    });
  });

  group('FinanceRepository atomic workflows', () {
    late AppDatabase db;
    late FinanceRepository repo;

    setUp(() {
      db = AppDatabase.openInMemory();
      db.seedDefaultData(
        companyName: 'Test SARL',
        currency: 'CDF',
        includeDemoData: false,
      );
      repo = FinanceRepository(db);
    });

    tearDown(() => db.close());

    Invoice newInvoice({required String productId, bool validate = false, String docType = 'invoice', double qty = 2}) {
      final customer = repo.saveCustomer(const Customer(id: '', name: 'Client Beta'));
      return repo.createInvoice(
        docType: docType,
        customerId: customer.id,
        issueDate: DateTime.now(),
        dueDate: DateTime.now().add(const Duration(days: 7)),
        currency: 'CDF',
        validateNow: validate,
        lines: [
          InvoiceLine(id: '', productId: productId, description: 'Article', quantity: qty, unitPriceMinor: 10000),
        ],
      );
    }

    Product newProduct() => repo.saveProduct(
          const Product(id: '', name: 'Sac de riz', purchasePriceMinor: 5000, salePriceMinor: 10000, stockQty: 10, avgCostMinor: 5000),
        );

    double stockOf(String id) => repo.listProducts().firstWhere((p) => p.id == id).stockQty;

    test('virement refusé si solde insuffisant ; suppression de dépense recrédite', () {
      final accounts = repo.listAccounts();
      final cash = accounts.first;
      final other = accounts.firstWhere((a) => a.id != cash.id);
      expect(cash.balanceMinor, 0);
      expect(
        () => repo.transferBetweenAccounts(fromAccountId: cash.id, toAccountId: other.id, amountMinor: 1000),
        throwsArgumentError,
      );

      repo.createExpense(date: DateTime.now(), amountMinor: 3000, accountId: cash.id);
      expect(repo.listAccounts().firstWhere((a) => a.id == cash.id).balanceMinor, -3000);
      final expense = repo.listExpenses().first;
      repo.deleteExpense(expense.id);
      repo.deleteExpense(expense.id); // 2e suppression sans effet
      expect(repo.listAccounts().firstWhere((a) => a.id == cash.id).balanceMinor, 0);
    });

    test('le résultat net déduit le coût d\'achat des marchandises vendues', () {
      final product = newProduct(); // CMP 5 000, prix de vente 10 000
      newInvoice(productId: product.id, validate: true, qty: 4); // CA 40 000, coût 20 000
      repo.createExpense(date: DateTime.now(), amountMinor: 3000);
      final s = repo.getDashboardSummary(
        from: DateTime.now().subtract(const Duration(days: 1)),
        to: DateTime.now().add(const Duration(days: 1)),
      );
      expect(s.revenueMinor, 40000);
      expect(s.costOfGoodsMinor, 20000);
      expect(s.netProfitMinor, 40000 - 20000 - 3000);
    });

    test('encaisser un brouillon le valide et décrémente le stock', () {
      final product = newProduct();
      final inv = newInvoice(productId: product.id);
      expect(inv.status, 'draft');
      expect(stockOf(product.id), 10);

      repo.recordInvoicePayment(
        invoiceId: inv.id, accountId: repo.listAccounts().first.id, amountMinor: 20000, method: 'Espèces',
      );
      expect(repo.getInvoiceById(inv.id)!.status, 'paid');
      expect(stockOf(product.id), 8);
    });

    test('refuse un paiement supérieur au reste à payer, ou sur un devis', () {
      final product = newProduct();
      final inv = newInvoice(productId: product.id, validate: true);
      final account = repo.listAccounts().first.id;
      expect(
        () => repo.recordInvoicePayment(invoiceId: inv.id, accountId: account, amountMinor: 20001, method: 'Espèces'),
        throwsArgumentError,
      );
      final quote = newInvoice(productId: product.id, docType: 'quote');
      expect(
        () => repo.recordInvoicePayment(invoiceId: quote.id, accountId: account, amountMinor: 1000, method: 'Espèces'),
        throwsStateError,
      );
      expect(repo.getInvoiceById(inv.id)!.paidTotalMinor, 0);
    });

    test('annuler une facture validée remet le stock ; une facture encaissée ne peut pas être annulée', () {
      final product = newProduct();
      final inv = newInvoice(productId: product.id, validate: true, qty: 3);
      expect(stockOf(product.id), 7);
      repo.cancelInvoice(inv.id);
      expect(repo.getInvoiceById(inv.id)!.status, 'cancelled');
      expect(stockOf(product.id), 10);

      final paid = newInvoice(productId: product.id, validate: true, qty: 1);
      repo.recordInvoicePayment(
        invoiceId: paid.id, accountId: repo.listAccounts().first.id, amountMinor: 5000, method: 'Espèces',
      );
      expect(() => repo.cancelInvoice(paid.id), throwsStateError);
      expect(stockOf(product.id), 9);
    });

    test('validating an invoice decrements stock, records payment and updates dashboard', () {
      final product = repo.saveProduct(
        const Product(
          id: '',
          name: 'Clé USB 64Go',
          purchasePriceMinor: 10000,
          salePriceMinor: 25000,
          stockQty: 10,
          avgCostMinor: 10000,
        ),
      );
      final customer = repo.saveCustomer(const Customer(id: '', name: 'Client Alpha'));
      final cash = repo.listAccounts().first;

      final inv = repo.createInvoice(
        docType: 'invoice',
        customerId: customer.id,
        issueDate: DateTime.now(),
        dueDate: DateTime.now().add(const Duration(days: 7)),
        currency: 'CDF',
        validateNow: true,
        lines: [
          InvoiceLine(
            id: '',
            productId: product.id,
            description: product.name,
            quantity: 3,
            unitPriceMinor: 25000,
          ),
        ],
      );

      expect(inv.totalMinor, 75000);
      expect(inv.status, 'sent');

      // Stock décrémenté de 10 -> 7
      final updatedProduct = repo.listProducts().firstWhere((p) => p.id == product.id);
      expect(updatedProduct.stockQty, 7);

      // Paiement partiel puis complet
      repo.recordInvoicePayment(
        invoiceId: inv.id,
        accountId: cash.id,
        amountMinor: 25000,
        method: 'Espèces',
      );
      expect(repo.getInvoiceById(inv.id)!.status, 'partial');

      repo.recordInvoicePayment(
        invoiceId: inv.id,
        accountId: cash.id,
        amountMinor: 50000,
        method: 'Espèces',
      );
      expect(repo.getInvoiceById(inv.id)!.status, 'paid');

      // Dépense & Dashboard
      repo.createExpense(date: DateTime.now(), amountMinor: 15000, note: 'Transport');
      final dash = repo.getDashboardSummary(
        from: DateTime(2020, 1, 1),
        to: DateTime.now().add(const Duration(days: 1)),
      );
      expect(dash.revenueMinor, 75000);
      expect(dash.expensesMinor, 15000);
      // CA 75 000 - coût des marchandises (3 × CMP 10 000) - dépenses 15 000
      expect(dash.costOfGoodsMinor, 30000);
      expect(dash.netProfitMinor, 30000);
    });

    test('receiving purchase updates stock and weighted average cost (CMP)', () {
      final p = repo.saveProduct(
        const Product(
          id: '',
          name: 'Cartouche Encre',
          purchasePriceMinor: 10000,
          salePriceMinor: 18000,
          stockQty: 10,
          avgCostMinor: 10000,
        ),
      );
      repo.createAndReceivePurchase(
        date: DateTime.now(),
        lines: [
          PurchaseLine(
            id: 'l1',
            productId: p.id,
            description: p.name,
            quantity: 10,
            unitCostMinor: 20000,
          ),
        ],
      );
      final updated = repo.listProducts().firstWhere((item) => item.id == p.id);
      expect(updated.stockQty, 20);
      expect(updated.avgCostMinor, 15000);
    });
  });

  testWidgets('KpiCard and BrandFooter render Prodige Finance branding', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Column(
            children: [
              KpiCard(
                label: 'Chiffre d’affaires',
                valueMinor: 2500000,
                currency: 'CDF',
                variant: KpiVariant.green,
                trend: 'up',
              ),
              BrandFooter(text: 'Votre partenaire pour une gestion financière intelligente'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Chiffre d’affaires'), findsOneWidget);
    expect(find.textContaining('2\u202F500\u202F000'), findsOneWidget);
    expect(find.text('Votre partenaire pour une gestion financière intelligente'), findsOneWidget);
  });
}
