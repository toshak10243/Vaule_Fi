import '../../../core/finance/clock.dart';
import '../../security/data/locked_access_guard.dart';
import '../../transactions/data/finance_repository.dart';
import '../../transactions/domain/finance_models.dart';

/// Deterministic RFC-4180 CSV exporter with spreadsheet formula-injection
/// mitigation. Always enforces [LockedAccessGuard] when supplied.
class CsvStatementExporter {
  const CsvStatementExporter({LockedAccessGuard? guard}) : _guard = guard;

  final LockedAccessGuard? _guard;

  static String escapeCell(String raw) {
    var safe = raw;
    if (safe.isNotEmpty) {
      final first = safe[0];
      if (first == '=' || first == '+' || first == '-' || first == '@') {
        safe = "'$safe";
      }
    }
    if (safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.contains('\r')) {
      return '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }

  String exportTransactions({
    required FinanceRepository repo,
    required String userId,
    DateRange? range,
    TransactionKind? kind,
    PaymentChannel? channel,
  }) {
    _guard?.requireUnlocked();
    final txs = repo.listTransactions(
      userId,
      range: range,
      kind: kind,
      channel: channel,
    );
    final lines = <String>[
      'date,kind,channel,account_id,category_id,amount,currency,remarks',
    ];
    for (final tx in txs) {
      lines.add(
        [
          escapeCell(tx.date.toIsoString()),
          escapeCell(tx.kind.name),
          escapeCell(tx.channel.name),
          escapeCell(tx.accountId),
          escapeCell(tx.categoryId),
          escapeCell(tx.amount.toDecimalString()),
          escapeCell(tx.amount.currency.code),
          escapeCell(tx.remarks),
        ].join(','),
      );
    }
    return lines.join('\r\n');
  }
}
