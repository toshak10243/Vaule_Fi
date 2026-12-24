import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

enum InvoiceStatus { draft, issued, partial, paid, overdue }

class InvoiceLineItem {
  const InvoiceLineItem({
    required this.description,
    required this.quantity,
    required this.unitRate,
  });

  final String description;
  final int quantity;
  final Money unitRate;

  Money get lineTotal => Money.fromMinor(quantity * unitRate.minorUnits);
}

class InvoiceRecord {
  InvoiceRecord({
    required this.id,
    required this.userId,
    required this.invoiceNumber,
    required this.clientId,
    required this.issueDate,
    required this.dueDate,
    required this.items,
    this.projectId,
    Money? discount,
    Money? tax,
    Money? paidAmount,
    this.status = InvoiceStatus.draft,
  }) : discount = discount ?? Money.zero(),
       tax = tax ?? Money.zero(),
       paidAmount = paidAmount ?? Money.zero();

  final String id;
  final String userId;
  final String invoiceNumber;
  final String clientId;
  final String? projectId;
  final LocalDate issueDate;
  final LocalDate dueDate;
  final List<InvoiceLineItem> items;
  final Money discount;
  final Money tax;
  final Money paidAmount;
  final InvoiceStatus status;

  Money get subtotal => Money.fromMinor(
    items.fold<int>(0, (sum, i) => sum + i.lineTotal.minorUnits),
  );

  Money get grandTotal => Money.fromMinor(
    subtotal.minorUnits - discount.minorUnits + tax.minorUnits,
  );

  Money get balanceDue {
    final diff = grandTotal.minorUnits - paidAmount.minorUnits;
    return Money.fromMinor(diff > 0 ? diff : 0);
  }
}
