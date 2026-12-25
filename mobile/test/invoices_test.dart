import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/invoices/data/encrypted_invoice_store.dart';
import 'package:valufi_app/features/invoices/domain/invoice_models.dart';
import 'package:valufi_app/features/security/data/locked_access_guard.dart';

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

  test(
    'EncryptedInvoiceStore persists across reopen, enforces unique numbering, isolates users, and respects lock',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_inv_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbFile = File('${dir.path}/invoices.db');
      const keyHex =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      var unlocked = true;
      final guard = LockedAccessGuard(
        isUnlocked: () => unlocked,
        currentGrant: () => null,
      );

      final s1 = EncryptedInvoiceStore.open(
        file: dbFile,
        keyHex: keyHex,
        guard: guard,
      );
      s1.saveInvoice(
        InvoiceRecord(
          id: 'inv-1',
          userId: 'u1',
          invoiceNumber: 'INV-2026-001',
          clientId: 'c-1',
          issueDate: LocalDate(2026, 12, 1),
          dueDate: LocalDate(2026, 12, 31),
          items: [
            InvoiceLineItem(
              description: 'Consulting',
              quantity: 1,
              unitRate: Money.fromMinor(5000000),
            ),
          ],
        ),
      );
      expect(
        () => s1.saveInvoice(
          InvoiceRecord(
            id: 'inv-dup',
            userId: 'u1',
            invoiceNumber: 'INV-2026-001',
            clientId: 'c-1',
            issueDate: LocalDate(2026, 12, 2),
            dueDate: LocalDate(2026, 12, 31),
            items: [
              InvoiceLineItem(
                description: 'Duplicate',
                quantity: 1,
                unitRate: Money.fromMinor(100000),
              ),
            ],
          ),
        ),
        throwsA(anything),
      );
      s1.close();

      final s2 = EncryptedInvoiceStore.open(
        file: dbFile,
        keyHex: keyHex,
        guard: guard,
      );
      addTearDown(s2.close);
      expect(s2.listInvoices('u1'), hasLength(1));
      expect(s2.listInvoices('u2'), isEmpty);

      unlocked = false;
      expect(
        () => s2.listInvoices('u1'),
        throwsA(isA<LockedAccessException>()),
      );
    },
  );
}
