import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/currency.dart';
import 'package:valufi_app/core/finance/finance_errors.dart';
import 'package:valufi_app/core/finance/ledger.dart';
import 'package:valufi_app/core/finance/money.dart';

void main() {
  group('Money', () {
    test('parses exact decimal strings into integer minor units (paise)', () {
      expect(Money.parse('125.50').minorUnits, 12550);
      expect(Money.parse('125.5').minorUnits, 12550);
      expect(Money.parse('125').minorUnits, 12500);
      expect(Money.parse('0.01').minorUnits, 1);
      expect(Money.parse('-10.05').minorUnits, -1005);
      expect(Money.parse('+0.20').minorUnits, 20);
      expect(Money.parse('999999999999.99').minorUnits, 99999999999999);
      expect(
        Money.parse('100.10') + Money.parse('0.20'),
        Money.fromMinor(10030),
      );
    });

    test('supports zero, negative, comparisons, formatting, and JSON', () {
      final zero = Money.zero();
      final neg = Money.parse('-25.75');
      final pos = Money.parse('25.75');

      expect(zero.isZero, isTrue);
      expect(neg.isNegative, isTrue);
      expect(pos.isPositive, isTrue);
      expect(neg.abs(), pos);
      expect(pos.negate(), neg);
      expect(neg < zero, isTrue);
      expect(pos > zero, isTrue);
      expect(pos.toDecimalString(), '25.75');
      expect(neg.toDecimalString(), '-25.75');
      expect(Money.fromJson(pos.toJson()), pos);
    });

    test('rejects invalid input, excess precision, and currency mismatch', () {
      for (final bad in ['', '   ', '1e3', '1,000.00', '₹50', 'abc', '1.']) {
        expect(
          () => Money.parse(bad),
          throwsA(
            isA<FinanceDomainException>().having(
              (e) => e.code,
              'code',
              FinanceDomainErrorCode.invalidAmount,
            ),
          ),
        );
      }

      expect(
        () => Money.parse('10.123'),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.precisionExceeded,
          ),
        ),
      );

      final inr = Money.fromMinor(100, currency: Currency.inr);
      final usd = Money.fromMinor(100, currency: Currency.fromCode('USD'));
      expect(
        () => inr + usd,
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.currencyMismatch,
          ),
        ),
      );
      expect(
        () => inr.compareTo(usd),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.currencyMismatch,
          ),
        ),
      );
    });

    test('detects signed 64-bit overflow bounds', () {
      final max = Money.fromMinor(9223372036854775807);
      final min = Money.fromMinor(-9223372036854775808);

      expect(
        () => max + Money.fromMinor(1),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.overflow,
          ),
        ),
      );
      expect(
        () => min - Money.fromMinor(1),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.overflow,
          ),
        ),
      );
      expect(
        () => min.negate(),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.overflow,
          ),
        ),
      );
    });

    test('applies explicit integer rounding policies', () {
      // 1 * 1 / 2 = 0.5
      final one = Money.fromMinor(1);
      expect(
        one.multiplyByRatio(
          numerator: 1,
          denominator: 2,
          rounding: RoundingMode.halfUp,
        ),
        Money.fromMinor(1),
      );
      expect(
        one.multiplyByRatio(
          numerator: 1,
          denominator: 2,
          rounding: RoundingMode.halfEven,
        ),
        Money.fromMinor(0),
      );
      expect(
        one.multiplyByRatio(
          numerator: 1,
          denominator: 2,
          rounding: RoundingMode.towardZero,
        ),
        Money.fromMinor(0),
      );
      // 3 * 1 / 2 = 1.5 -> rounds to even (2)
      expect(
        Money.fromMinor(3).multiplyByRatio(
          numerator: 1,
          denominator: 2,
          rounding: RoundingMode.halfEven,
        ),
        Money.fromMinor(2),
      );
    });
  });

  group('Clock, LocalDate, and DateRange', () {
    test('FixedClock enforces UTC timestamps', () {
      final utc = DateTime.utc(2026, 4, 1, 9, 30);
      expect(FixedClock(utc).nowUtc(), utc);

      final local = DateTime(2026, 4, 1, 9, 30);
      expect(
        () => FixedClock(local),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.nonUtcTimestamp,
          ),
        ),
      );
    });

    test('handles leap years and month boundaries accurately', () {
      expect(LocalDate.isLeapYear(2024), isTrue);
      expect(LocalDate.isLeapYear(2000), isTrue);
      expect(LocalDate.isLeapYear(1900), isFalse);
      expect(LocalDate.isLeapYear(2025), isFalse);
      expect(LocalDate.daysInMonth(2024, 2), 29);
      expect(LocalDate.daysInMonth(2025, 2), 28);
      expect(
        () => LocalDate(2025, 2, 29),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.invalidDate,
          ),
        ),
      );
    });

    test('computes half-open [startInclusive, endExclusive) ranges', () {
      final day = LocalDate(2026, 2, 28);
      final daily = DateRange.daily(day);
      expect(daily.contains(day), isTrue);
      expect(daily.contains(LocalDate(2026, 3, 1)), isFalse);

      // 2026-12-20 is Sunday (weekday 7); Monday-start week is Dec 14 .. Dec 21.
      final weekly = DateRange.weekly(LocalDate(2026, 12, 20));
      expect(weekly.startInclusive, LocalDate(2026, 12, 14));
      expect(weekly.endExclusive, LocalDate(2026, 12, 21));

      final dec = DateRange.monthly(2026, 12);
      expect(dec.startInclusive, LocalDate(2026, 12, 1));
      expect(dec.endExclusive, LocalDate(2027, 1, 1));

      // Apr-Mar FY: Feb 2026 belongs to FY 2025-26.
      final fy = DateRange.fiscalYear(LocalDate(2026, 2, 10));
      expect(fy.startInclusive, LocalDate(2025, 4, 1));
      expect(fy.endExclusive, LocalDate(2026, 4, 1));
    });
  });

  group('Ledger invariants and transfers', () {
    final now = FixedClock(DateTime.utc(2026, 12, 20, 12, 0)).nowUtc();
    final day = LocalDate.fromUtc(now);

    final equity = LedgerAccount(
      id: 'eq_opening',
      name: 'Opening Balance Equity',
      accountClass: AccountClass.equity,
    );
    final bankA = LedgerAccount(
      id: 'bank_a',
      name: 'Bank A',
      accountClass: AccountClass.asset,
    );
    final bankB = LedgerAccount(
      id: 'bank_b',
      name: 'Bank B',
      accountClass: AccountClass.asset,
    );
    final cash = LedgerAccount(
      id: 'cash',
      name: 'Cash Wallet',
      accountClass: AccountClass.asset,
    );
    final salary = LedgerAccount(
      id: 'inc_salary',
      name: 'Salary',
      accountClass: AccountClass.income,
    );
    final food = LedgerAccount(
      id: 'exp_food',
      name: 'Food',
      accountClass: AccountClass.expense,
    );
    final fees = LedgerAccount(
      id: 'exp_fee',
      name: 'Bank Fee',
      accountClass: AccountClass.expense,
    );

    test('rejects unbalanced transactions and invalid postings', () {
      expect(
        () => JournalTransaction(
          id: 'bad-1',
          kind: TransactionKind.expense,
          occurredAtUtc: now,
          effectiveDate: day,
          postings: [
            LedgerPosting(
              account: food,
              direction: PostingDirection.debit,
              amount: Money.parse('100.00'),
            ),
            LedgerPosting(
              account: bankA,
              direction: PostingDirection.credit,
              amount: Money.parse('99.99'),
            ),
          ],
        ),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.unbalancedTransaction,
          ),
        ),
      );

      expect(
        () => LedgerPosting(
          account: bankA,
          direction: PostingDirection.debit,
          amount: Money.zero(),
        ),
        throwsA(
          isA<FinanceDomainException>().having(
            (e) => e.code,
            'code',
            FinanceDomainErrorCode.invalidPosting,
          ),
        ),
      );
    });

    test(
      'models openings, income, expenses, transfers (incl. fee), and reversals without double counting',
      () {
        final txs = <JournalTransaction>[
          // Opening ₹5,000 (equity, NOT income)
          LedgerFactory.openingAsset(
            id: 'tx-open',
            assetAccount: bankA,
            equityAccount: equity,
            amount: Money.parse('5000.00'),
            occurredAtUtc: now,
            effectiveDate: day,
          ),
          // Salary ₹10,000
          LedgerFactory.income(
            id: 'tx-inc',
            destinationAsset: bankA,
            incomeAccount: salary,
            amount: Money.parse('10000.00'),
            occurredAtUtc: now,
            effectiveDate: day,
          ),
          // Transfer Bank A -> Bank B ₹2,000 (neutral)
          LedgerFactory.transfer(
            id: 'tx-tr-bank',
            fromAccount: bankA,
            toAccount: bankB,
            amount: Money.parse('2000.00'),
            occurredAtUtc: now,
            effectiveDate: day,
          ),
          // ATM withdrawal Bank A -> Cash ₹3,000 with ₹20 fee (only ₹20 is expense!)
          LedgerFactory.transfer(
            id: 'tx-tr-cash',
            fromAccount: bankA,
            toAccount: cash,
            amount: Money.parse('3000.00'),
            fee: Money.parse('20.00'),
            feeExpenseAccount: fees,
            occurredAtUtc: now,
            effectiveDate: day,
          ),
          // Deposit Cash -> Bank B ₹500 (neutral)
          LedgerFactory.transfer(
            id: 'tx-tr-deposit',
            fromAccount: cash,
            toAccount: bankB,
            amount: Money.parse('500.00'),
            occurredAtUtc: now,
            effectiveDate: day,
          ),
          // Expense ₹1,000 from Bank B
          LedgerFactory.expense(
            id: 'tx-exp',
            expenseAccount: food,
            fundingAccount: bankB,
            amount: Money.parse('1000.00'),
            occurredAtUtc: now,
            effectiveDate: day,
          ),
        ];

        // Reverse a duplicate expense of ₹400 to confirm net impact is zero.
        final dupExpense = LedgerFactory.expense(
          id: 'tx-dup',
          expenseAccount: food,
          fundingAccount: cash,
          amount: Money.parse('400.00'),
          occurredAtUtc: now,
          effectiveDate: day,
        );
        final reversal = LedgerFactory.reverse(
          id: 'tx-rev',
          original: dupExpense,
          occurredAtUtc: now,
          effectiveDate: day,
        );
        txs.addAll([dupExpense, reversal]);

        expect(
          LedgerSummaryCalculator.accountBalance(
            account: bankA,
            transactions: txs,
          ),
          Money.parse('9980.00'), // 5000 + 10000 - 2000 - 3000 - 20
        );
        expect(
          LedgerSummaryCalculator.accountBalance(
            account: bankB,
            transactions: txs,
          ),
          Money.parse('1500.00'), // 2000 + 500 - 1000
        );
        expect(
          LedgerSummaryCalculator.accountBalance(
            account: cash,
            transactions: txs,
          ),
          Money.parse('2500.00'), // 3000 - 500 (- 400 + 400)
        );
        expect(
          LedgerSummaryCalculator.totalIncome(
            transactions: txs,
            currency: Currency.inr,
          ),
          Money.parse('10000.00'),
        );
        expect(
          LedgerSummaryCalculator.totalExpense(
            transactions: txs,
            currency: Currency.inr,
          ),
          Money.parse('1020.00'), // 1000 food + 20 fee
        );
        expect(
          LedgerSummaryCalculator.netSavings(
            transactions: txs,
            currency: Currency.inr,
          ),
          Money.parse('8980.00'),
        );
      },
    );

    test(
      'property-style invariant: 100 synthetic balanced journals sum to 0',
      () {
        for (var i = 1; i <= 100; i++) {
          final tx = LedgerFactory.transfer(
            id: 'prop-$i',
            fromAccount: bankA,
            toAccount: bankB,
            amount: Money.fromMinor(i * 137),
            fee: i.isEven ? Money.fromMinor(i * 3) : null,
            feeExpenseAccount: i.isEven ? fees : null,
            occurredAtUtc: now,
            effectiveDate: day,
          );
          final sum = tx.postings.fold<BigInt>(
            BigInt.zero,
            (acc, p) => acc + p.signedMinorUnits,
          );
          expect(sum, BigInt.zero);
        }
      },
    );
  });
}
