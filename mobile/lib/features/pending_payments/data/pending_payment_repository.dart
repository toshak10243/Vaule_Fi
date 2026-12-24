import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';
import '../../security/data/locked_access_guard.dart';
import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';
import '../domain/pending_payment_models.dart';

class PendingPaymentService {
  PendingPaymentService({
    required FinanceRepository financeRepo,
    LockedAccessGuard? guard,
  }) : _financeRepo = financeRepo,
       _guard = guard;

  final FinanceRepository _financeRepo;
  final LockedAccessGuard? _guard;
  final Map<String, PendingPayment> _items = {};
  final Set<String> _appliedSettlementIds = {};

  void savePayment(PendingPayment payment) {
    _guard?.requireUnlocked();
    if (payment.originalAmount.minorUnits <= 0) {
      throw ArgumentError('Original amount must be positive.');
    }
    final existing = _items[payment.id];
    if (existing != null &&
        existing.userId == payment.userId &&
        payment.originalAmount.minorUnits < existing.settledAmount.minorUnits) {
      throw ArgumentError(
        'Cannot reduce original amount below already settled amount.',
      );
    }
    _items[payment.id] = payment;
  }

  List<PendingPayment> listPayments(String userId) {
    _guard?.requireUnlocked();
    return _items.values
        .where((p) => p.userId == userId)
        .toList(growable: false);
  }

  PendingPayment settle({
    required String userId,
    required String paymentId,
    required String settlementId,
    required String accountId,
    required Money amount,
    required LocalDate date,
    PaymentChannel channel = PaymentChannel.digital,
  }) {
    _guard?.requireUnlocked();
    if (_appliedSettlementIds.contains(settlementId)) {
      final existing = _items[paymentId];
      if (existing != null && existing.userId == userId) return existing;
    }
    final payment = _items[paymentId];
    if (payment == null || payment.userId != userId) {
      throw StateError('Pending payment not found for user.');
    }
    if (amount.minorUnits <= 0) {
      throw ArgumentError('Settlement amount must be positive.');
    }
    if (amount.minorUnits > payment.remainingAmount.minorUnits) {
      throw ArgumentError('Settlement exceeds remaining amount.');
    }

    final txKind = payment.kind == PendingPaymentKind.receivable
        ? TransactionKind.income
        : TransactionKind.expense;
    _financeRepo.saveTransaction(
      FinanceTransaction(
        id: 'tx-settle-$settlementId',
        userId: userId,
        accountId: accountId,
        categoryId: payment.categoryId,
        kind: txKind,
        channel: channel,
        amount: amount,
        date: date,
        remarks: 'Settlement for ${payment.counterparty}',
      ),
    );
    final updated = payment.copyWith(
      settledAmount: Money.fromMinor(
        payment.settledAmount.minorUnits + amount.minorUnits,
      ),
    );
    _items[paymentId] = updated;
    _appliedSettlementIds.add(settlementId);
    return updated;
  }
}
