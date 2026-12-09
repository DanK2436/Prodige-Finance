import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../core/utils/money.dart';
import '../../domain/models/entities.dart';

/// Génération PDF (A4 et ticket thermique 80 mm) conforme à l'identité Prodige Finance.
class PdfInvoiceService {
  PdfInvoiceService._();

  static const _brandGreen = PdfColor.fromInt(0xFF046820);
  static const _nightGreen = PdfColor.fromInt(0xFF042C24);
  static const _paleGreen = PdfColor.fromInt(0xFFD0E8CC);
  static const _ink = PdfColor.fromInt(0xFF001C10);
  static const _muted = PdfColor.fromInt(0xFF475A4F);

  static Future<Uint8List> buildA4Invoice({
    required CompanyInfo company,
    required Invoice invoice,
    Customer? customer,
  }) async {
    final doc = pw.Document();
    final dateFmt = DateFormat('dd/MM/yyyy');
    final docTitle = switch (invoice.docType) {
      'quote' => 'DEVIS',
      'delivery' => 'BON DE LIVRAISON',
      'credit_note' => 'NOTE DE CRÉDIT',
      _ => 'FACTURE',
    };

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    company.name,
                    style: const pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink),
                  ),
                  if (company.address.isNotEmpty) pw.Text(company.address, style: const pw.TextStyle(color: _muted, fontSize: 10)),
                  if (company.phone.isNotEmpty) pw.Text('Tél : ${company.phone}', style: const pw.TextStyle(color: _muted, fontSize: 10)),
                  if (company.taxId.isNotEmpty) pw.Text('NIF / ID Nat : ${company.taxId}', style: const pw.TextStyle(color: _muted, fontSize: 10)),
                ],
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: pw.BoxDecoration(
                  color: _nightGreen,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(docTitle, style: const pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 16)),
                    pw.Text(invoice.number, style: const pw.TextStyle(color: _paleGreen, fontSize: 11)),
                    pw.SizedBox(height: 4),
                    pw.Text('Date : ${dateFmt.format(invoice.issueDate)}', style: const pw.TextStyle(color: PdfColors.white, fontSize: 9)),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 24),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: const PdfColor.fromInt(0xFFDCE5DD)),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('CLIENT', style: const pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _brandGreen)),
                    pw.SizedBox(height: 4),
                    pw.Text(customer?.name ?? invoice.customerName ?? 'Client comptoir', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _ink)),
                    if (customer != null && customer.phone.isNotEmpty) pw.Text(customer.phone, style: const pw.TextStyle(fontSize: 10, color: _muted)),
                    if (customer != null && customer.address.isNotEmpty) pw.Text(customer.address, style: const pw.TextStyle(fontSize: 10, color: _muted)),
                  ],
                ),
                if (invoice.dueDate != null)
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('ÉCHÉANCE', style: const pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _muted)),
                      pw.Text(dateFmt.format(invoice.dueDate!), style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _ink)),
                    ],
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 20),
          pw.TableHelper.fromTextArray(
            headerStyle: const pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: _brandGreen),
            cellStyle: const pw.TextStyle(fontSize: 10, color: _ink),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            headers: ['Désignation', 'Qté', 'Prix unit.', 'TVA', 'Total'],
            data: [
              for (final line in invoice.lines)
                [
                  line.description,
                  line.quantity.toStringAsFixed(line.quantity % 1 == 0 ? 0 : 2),
                  Money.formatMinor(line.unitPriceMinor, invoice.currency),
                  '${line.taxRate.toStringAsFixed(0)} %',
                  Money.formatMinor(line.lineTotalMinor, invoice.currency),
                ],
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              width: 220,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFF2F5F1),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                children: [
                  _totalRow('Sous-total HT', Money.formatMinor(invoice.subtotalMinor, invoice.currency)),
                  _totalRow('TVA', Money.formatMinor(invoice.taxTotalMinor, invoice.currency)),
                  if (invoice.discountMinor > 0)
                    _totalRow('Remise', '-${Money.formatMinor(invoice.discountMinor, invoice.currency)}'),
                  pw.Divider(),
                  _totalRow('TOTAL TTC', Money.formatMinor(invoice.totalMinor, invoice.currency), bold: true),
                  _totalRow('Payé', Money.formatMinor(invoice.paidTotalMinor, invoice.currency)),
                  _totalRow('Reste à payer', Money.formatMinor(invoice.balanceDueMinor, invoice.currency), bold: true),
                ],
              ),
            ),
          ),
          if (invoice.notes.isNotEmpty) ...[
            pw.SizedBox(height: 20),
            pw.Text('Notes : ${invoice.notes}', style: const pw.TextStyle(fontSize: 10, color: _muted)),
          ],
          pw.Spacer(),
          pw.Divider(color: const PdfColor.fromInt(0xFFDCE5DD)),
          pw.Center(
            child: pw.Text(
              'Généré avec Prodige Finance — Votre partenaire pour une gestion financière intelligente',
              style: const pw.TextStyle(fontSize: 8, color: _muted, fontStyle: pw.FontStyle.italic),
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> buildThermalTicket80mm({
    required CompanyInfo company,
    required Invoice invoice,
  }) async {
    final doc = pw.Document();
    final dateFmt = DateFormat('dd/MM/yyyy HH:mm');
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(8),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Center(child: pw.Text(company.name, style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12))),
            if (company.phone.isNotEmpty) pw.Center(child: pw.Text(company.phone, style: const pw.TextStyle(fontSize: 8))),
            pw.Divider(),
            pw.Text('Ticket : ${invoice.number}', style: const pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
            pw.Text('Date : ${dateFmt.format(invoice.issueDate)}', style: const pw.TextStyle(fontSize: 8)),
            pw.Text('Client : ${invoice.customerName ?? 'Comptoir'}', style: const pw.TextStyle(fontSize: 8)),
            pw.Divider(),
            for (final l in invoice.lines)
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(child: pw.Text('${l.quantity.toStringAsFixed(0)}x ${l.description}', style: const pw.TextStyle(fontSize: 8))),
                  pw.Text(Money.formatMinor(l.lineTotalMinor, invoice.currency), style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
            pw.Divider(),
            _totalRow('TOTAL', Money.formatMinor(invoice.totalMinor, invoice.currency), bold: true),
            _totalRow('PAYÉ', Money.formatMinor(invoice.paidTotalMinor, invoice.currency)),
            pw.SizedBox(height: 8),
            pw.Center(child: pw.Text('Merci pour votre confiance !', style: const pw.TextStyle(fontSize: 8))),
          ],
        ),
      ),
    );
    return doc.save();
  }

  static pw.Widget _totalRow(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: bold ? 11 : 9,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [pw.Text(label, style: style), pw.Text(value, style: style)],
      ),
    );
  }
}
