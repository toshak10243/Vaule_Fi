import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

enum PaymentChannel { cash, digital }

enum TransactionKind { income, expense, transfer }

enum FinanceAccountType { bank, cashWallet, creditCardLiability }

class FinanceAccount {
  const FinanceAccount({
    required this.id,
    required this.userId,
    required this.name,
    required this.type,
    required this.openingBalance,
    this.isArchived = false,
  });

  final String id;
  final String userId;
  final String name;
  final FinanceAccountType type;
  final Money openingBalance;
  final bool isArchived;
}

class FinanceCategory {
  const FinanceCategory({
    required this.id,
    required this.userId,
    required this.name,
    required this.kind,
  });

  final String id;
  final String userId;
  final String name;
  final TransactionKind kind;
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.userId,
    required this.accountId,
    this.destinationAccountId,
    required this.categoryId,
    required this.kind,
    required this.channel,
    required this.amount,
    required this.date,
    this.remarks = '',
  });

  final String id;
  final String userId;
  final String accountId;
  final String? destinationAccountId;
  final String categoryId;
  final TransactionKind kind;
  final PaymentChannel channel;
  final Money amount;
  final LocalDate date;
  final String remarks;
}
