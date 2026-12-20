import 'clock.dart';
import 'currency.dart';
import 'finance_errors.dart';
import 'money.dart';

/// Accounting normal-balance classifications (docs/01_PRODUCT_REQUIREMENTS.md [P-05]).
enum AccountClass {
  asset,
  liability,
  income,
  expense,
  equity;

  /// Asset and expense accounts are debit-normal; liability, income, and equity are credit-normal.
  bool get isDebitNormal =>
      this == AccountClass.asset || this == AccountClass.expense;
}

/// Immutable ledger account identity.
final class LedgerAccount {
  LedgerAccount({
    required this.id,
    required this.name,
    required this.accountClass,
    this.currency = Currency.inr,
  }) {
    if (id.trim().isEmpty) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidAccount,
        'LedgerAccount id must not be empty.',
      );
    }
    if (name.trim().isEmpty) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidAccount,
        'LedgerAccount name must not be empty.',
      );
    }
  }

  final String id;
  final String name;
  final AccountClass accountClass;
  final Currency currency;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is LedgerAccount && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

enum PostingDirection { debit, credit }

/// Single immutable debit or credit line within a balanced [JournalTransaction].
///
/// Amounts are always strictly positive; direction determines sign
/// (debit = `+`, credit = `-`).
final class LedgerPosting {
  LedgerPosting({
    required this.account,
    required this.direction,
    required this.amount,
  }) {
    if (!amount.isPositive) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidPosting,
        'Posting amount must be strictly positive.',
      );
    }
    if (account.currency != amount.currency) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.currencyMismatch,
        'Posting currency ${amount.currency.code} does not match account ${account.id} currency ${account.currency.code}.',
      );
    }
  }

  final LedgerAccount account;
  final PostingDirection direction;
  final Money amount;

  /// Signed integer minor units: debit positive, credit negative.
  BigInt get signedMinorUnits => direction == PostingDirection.debit
      ? BigInt.from(amount.minorUnits)
      : -BigInt.from(amount.minorUnits);

  LedgerPosting inverted() => LedgerPosting(
    account: account,
    direction: direction == PostingDirection.debit
        ? PostingDirection.credit
        : PostingDirection.debit,
    amount: amount,
  );
}

enum TransactionKind { openingBalance, income, expense, transfer, reversal }

/// Immutable, validated, double-entry journal transaction.
///
/// Invariants enforced at construction:
/// - Non-empty id
/// - UTC `occurredAtUtc`
/// - At least two postings
/// - Single consistent currency
/// - Strictly positive posting amounts
/// - Exact zero-sum balance (`sum(signedMinorUnits) == 0`)
final class JournalTransaction {
  JournalTransaction({
    required this.id,
    required this.kind,
    required this.occurredAtUtc,
    required this.effectiveDate,
    required List<LedgerPosting> postings,
    this.description = '',
    this.reversalOfId,
  }) : postings = List.unmodifiable(postings) {
    if (id.trim().isEmpty) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidPosting,
        'JournalTransaction id must not be empty.',
      );
    }
    if (!occurredAtUtc.isUtc) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.nonUtcTimestamp,
        'JournalTransaction occurredAtUtc must be UTC.',
      );
    }
    if (this.postings.length < 2) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.unbalancedTransaction,
        'JournalTransaction must contain at least two postings.',
      );
    }
    if (kind == TransactionKind.reversal &&
        (reversalOfId == null || reversalOfId!.trim().isEmpty)) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidReversal,
        'Reversal transaction must reference reversalOfId.',
      );
    }

    final expectedCurrency = this.postings.first.amount.currency;
    var balance = BigInt.zero;
    for (final posting in this.postings) {
      if (posting.amount.currency != expectedCurrency) {
        throw FinanceDomainException(
          FinanceDomainErrorCode.currencyMismatch,
          'All postings in a transaction must share currency ${expectedCurrency.code}.',
        );
      }
      balance += posting.signedMinorUnits;
    }
    if (balance != BigInt.zero) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.unbalancedTransaction,
        'Transaction postings do not balance to zero.',
      );
    }
  }

  final String id;
  final TransactionKind kind;
  final DateTime occurredAtUtc;
  final LocalDate effectiveDate;
  final List<LedgerPosting> postings;
  final String description;
  final String? reversalOfId;

  Currency get currency => postings.first.amount.currency;
}

/// Pure factory constructing validated, balanced ValuFi ledger transactions.
abstract final class LedgerFactory {
  /// Opening balance for an asset account (debit asset, credit equity — never income).
  static JournalTransaction openingAsset({
    required String id,
    required LedgerAccount assetAccount,
    required LedgerAccount equityAccount,
    required Money amount,
    required DateTime occurredAtUtc,
    required LocalDate effectiveDate,
    String description = 'Opening balance',
  }) {
    _requireClass(assetAccount, AccountClass.asset);
    _requireClass(equityAccount, AccountClass.equity);
    return JournalTransaction(
      id: id,
      kind: TransactionKind.openingBalance,
      occurredAtUtc: occurredAtUtc,
      effectiveDate: effectiveDate,
      description: description,
      postings: [
        LedgerPosting(
          account: assetAccount,
          direction: PostingDirection.debit,
          amount: amount,
        ),
        LedgerPosting(
          account: equityAccount,
          direction: PostingDirection.credit,
          amount: amount,
        ),
      ],
    );
  }

  /// Opening balance for a liability account (debit equity, credit liability).
  static JournalTransaction openingLiability({
    required String id,
    required LedgerAccount liabilityAccount,
    required LedgerAccount equityAccount,
    required Money amount,
    required DateTime occurredAtUtc,
    required LocalDate effectiveDate,
    String description = 'Opening liability',
  }) {
    _requireClass(liabilityAccount, AccountClass.liability);
    _requireClass(equityAccount, AccountClass.equity);
    return JournalTransaction(
      id: id,
      kind: TransactionKind.openingBalance,
      occurredAtUtc: occurredAtUtc,
      effectiveDate: effectiveDate,
      description: description,
      postings: [
        LedgerPosting(
          account: equityAccount,
          direction: PostingDirection.debit,
          amount: amount,
        ),
        LedgerPosting(
          account: liabilityAccount,
          direction: PostingDirection.credit,
          amount: amount,
        ),
      ],
    );
  }

  /// Income received into an asset account (debit asset, credit income).
  static JournalTransaction income({
    required String id,
    required LedgerAccount destinationAsset,
    required LedgerAccount incomeAccount,
    required Money amount,
    required DateTime occurredAtUtc,
    required LocalDate effectiveDate,
    String description = '',
  }) {
    _requireClass(destinationAsset, AccountClass.asset);
    _requireClass(incomeAccount, AccountClass.income);
    return JournalTransaction(
      id: id,
      kind: TransactionKind.income,
      occurredAtUtc: occurredAtUtc,
      effectiveDate: effectiveDate,
      description: description,
      postings: [
        LedgerPosting(
          account: destinationAsset,
          direction: PostingDirection.debit,
          amount: amount,
        ),
        LedgerPosting(
          account: incomeAccount,
          direction: PostingDirection.credit,
          amount: amount,
        ),
      ],
    );
  }

  /// Expense paid from an asset or liability (e.g., credit card) account.
  static JournalTransaction expense({
    required String id,
    required LedgerAccount expenseAccount,
    required LedgerAccount fundingAccount,
    required Money amount,
    required DateTime occurredAtUtc,
    required LocalDate effectiveDate,
    String description = '',
  }) {
    _requireClass(expenseAccount, AccountClass.expense);
    if (fundingAccount.accountClass != AccountClass.asset &&
        fundingAccount.accountClass != AccountClass.liability) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidAccount,
        'Expense funding account must be an asset or liability.',
      );
    }
    return JournalTransaction(
      id: id,
      kind: TransactionKind.expense,
      occurredAtUtc: occurredAtUtc,
      effectiveDate: effectiveDate,
      description: description,
      postings: [
        LedgerPosting(
          account: expenseAccount,
          direction: PostingDirection.debit,
          amount: amount,
        ),
        LedgerPosting(
          account: fundingAccount,
          direction: PostingDirection.credit,
          amount: amount,
        ),
      ],
    );
  }

  /// Internal transfer between two distinct accounts (never income/expense).
  ///
  /// Optional [fee] + [feeExpenseAccount] posts the fee separately as an expense
  /// while keeping the principal transfer neutral.
  static JournalTransaction transfer({
    required String id,
    required LedgerAccount fromAccount,
    required LedgerAccount toAccount,
    required Money amount,
    required DateTime occurredAtUtc,
    required LocalDate effectiveDate,
    Money? fee,
    LedgerAccount? feeExpenseAccount,
    String description = 'Transfer',
  }) {
    if (fromAccount == toAccount) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidTransfer,
        'Cannot transfer between the same account.',
      );
    }
    if ((fromAccount.accountClass != AccountClass.asset &&
            fromAccount.accountClass != AccountClass.liability) ||
        (toAccount.accountClass != AccountClass.asset &&
            toAccount.accountClass != AccountClass.liability)) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidTransfer,
        'Transfers are only allowed between asset or liability accounts.',
      );
    }

    final postings = <LedgerPosting>[
      LedgerPosting(
        account: toAccount,
        direction: PostingDirection.debit,
        amount: amount,
      ),
      LedgerPosting(
        account: fromAccount,
        direction: PostingDirection.credit,
        amount: amount,
      ),
    ];

    if (fee != null && fee.isPositive) {
      if (feeExpenseAccount == null ||
          feeExpenseAccount.accountClass != AccountClass.expense) {
        throw const FinanceDomainException(
          FinanceDomainErrorCode.invalidTransfer,
          'Transfer fee requires an expense account.',
        );
      }
      postings.add(
        LedgerPosting(
          account: feeExpenseAccount,
          direction: PostingDirection.debit,
          amount: fee,
        ),
      );
      postings.add(
        LedgerPosting(
          account: fromAccount,
          direction: PostingDirection.credit,
          amount: fee,
        ),
      );
    }

    return JournalTransaction(
      id: id,
      kind: TransactionKind.transfer,
      occurredAtUtc: occurredAtUtc,
      effectiveDate: effectiveDate,
      description: description,
      postings: postings,
    );
  }

  /// Creates an atomic compensating reversal transaction inverting every posting.
  static JournalTransaction reverse({
    required String id,
    required JournalTransaction original,
    required DateTime occurredAtUtc,
    required LocalDate effectiveDate,
    String description = '',
  }) {
    if (original.kind == TransactionKind.reversal) {
      throw const FinanceDomainException(
        FinanceDomainErrorCode.invalidReversal,
        'Cannot reverse an existing reversal directly.',
      );
    }
    return JournalTransaction(
      id: id,
      kind: TransactionKind.reversal,
      occurredAtUtc: occurredAtUtc,
      effectiveDate: effectiveDate,
      description: description.isEmpty
          ? 'Reversal of ${original.id}'
          : description,
      reversalOfId: original.id,
      postings: original.postings.map((p) => p.inverted()).toList(),
    );
  }

  static void _requireClass(LedgerAccount account, AccountClass expected) {
    if (account.accountClass != expected) {
      throw FinanceDomainException(
        FinanceDomainErrorCode.invalidAccount,
        'Account ${account.id} must have class ${expected.name}.',
      );
    }
  }
}

/// Deterministic reporting calculator matching PRD [P-05].
///
/// Internal transfers are strictly excluded from income and expense totals.
abstract final class LedgerSummaryCalculator {
  /// Returns the natural balance of [account] across [transactions].
  ///
  /// For debit-normal accounts (asset, expense), debit increases balance.
  /// For credit-normal accounts (liability, income, equity), credit increases balance.
  static Money accountBalance({
    required LedgerAccount account,
    required Iterable<JournalTransaction> transactions,
    DateRange? range,
  }) {
    var netDebitMinusCredit = BigInt.zero;
    for (final tx in transactions) {
      if (range != null && !range.contains(tx.effectiveDate)) continue;
      for (final p in tx.postings) {
        if (p.account == account) {
          netDebitMinusCredit += p.signedMinorUnits;
        }
      }
    }
    final natural = account.accountClass.isDebitNormal
        ? netDebitMinusCredit
        : -netDebitMinusCredit;
    return Money.fromMinor(natural.toInt(), currency: account.currency);
  }

  /// Net income credits minus debits (after reversals) within [range].
  static Money totalIncome({
    required Iterable<JournalTransaction> transactions,
    required Currency currency,
    DateRange? range,
  }) {
    var creditMinusDebit = BigInt.zero;
    for (final tx in transactions) {
      if (range != null && !range.contains(tx.effectiveDate)) continue;
      for (final p in tx.postings) {
        if (p.account.accountClass == AccountClass.income) {
          if (p.amount.currency != currency) {
            throw FinanceDomainException(
              FinanceDomainErrorCode.currencyMismatch,
              'Cannot sum mixed currencies in totalIncome.',
            );
          }
          creditMinusDebit -= p.signedMinorUnits;
        }
      }
    }
    return Money.fromMinor(creditMinusDebit.toInt(), currency: currency);
  }

  /// Net expense debits minus credits (after refunds/reversals) within [range].
  static Money totalExpense({
    required Iterable<JournalTransaction> transactions,
    required Currency currency,
    DateRange? range,
  }) {
    var debitMinusCredit = BigInt.zero;
    for (final tx in transactions) {
      if (range != null && !range.contains(tx.effectiveDate)) continue;
      for (final p in tx.postings) {
        if (p.account.accountClass == AccountClass.expense) {
          if (p.amount.currency != currency) {
            throw FinanceDomainException(
              FinanceDomainErrorCode.currencyMismatch,
              'Cannot sum mixed currencies in totalExpense.',
            );
          }
          debitMinusCredit += p.signedMinorUnits;
        }
      }
    }
    return Money.fromMinor(debitMinusCredit.toInt(), currency: currency);
  }

  /// Net savings = actual income − net expense.
  static Money netSavings({
    required Iterable<JournalTransaction> transactions,
    required Currency currency,
    DateRange? range,
  }) {
    return totalIncome(
          transactions: transactions,
          currency: currency,
          range: range,
        ) -
        totalExpense(
          transactions: transactions,
          currency: currency,
          range: range,
        );
  }
}
