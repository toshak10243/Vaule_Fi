import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/invoices/domain/invoice_models.dart';

void main() {
  test(
    'InvoiceRecord computes exact minor-unit subtotal, tax, discount, and balance due',
    () {
      final inv = InvoiceRecord(
        id: 'inv-1',
        userId: 'u1',
        invoiceNumber: 'INV-2026-001',
        clientId: 'c-1',
        projectId: 'p-1',
        issueDate: LocalDate(2026, 12, 1),
        dueDate: LocalDate(2026, 12, 31),
        items: [
          InvoiceLineItem(
            description: 'UI Design',
            quantity: 2,
            unitRate: Money.fromMinor(2500000),
          ),
          InvoiceLineItem(
            description: 'Development',
            quantity: 1,
            unitRate: Money.fromMinor(3000000),
          ),
        ],
        discount: Money.fromMinor(500000),
        tax: Money.fromMinor(1350000),
        paidAmount: Money.fromMinor(2000000),
      );
      expect(inv.subtotal.toDecimalString(), '80000.00');
      expect(inv.grandTotal.toDecimalString(), '88500.00');
      expect(inv.balanceDue.toDecimalString(), '68500.00');
    },
  );
}
