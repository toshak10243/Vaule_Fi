import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_mobile/core/finance/clock.dart';
import 'package:valufi_mobile/core/finance/money.dart';
import 'package:valufi_mobile/features/insights/domain/insights_models.dart';
import 'package:valufi_mobile/features/transactions/domain/finance_models.dart';

class _FakeExternalInsightsProvider implements ExternalInsightsProvider {
  int callCount = 0;

  @override
  Future<List<FinancialInsight>> generateInsights({
    required List<FinanceTransaction> transactions,
    required InsightsConsentState consent,
    Map<String, String> categoryNames = const {},
  }) async {
    callCount++;
    return [
      FinancialInsight(
        id: 'ext-1',
        title: 'External AI Insight',
        message: 'Generated with explicit consent.',
        severity: InsightSeverity.info,
        source: InsightSource.externalAiWithConsent,
        generatedAt: DateTime.utc(2026, 12, 25),
      ),
    ];
  }
}

FinanceTransaction _tx({
  required String id,
  required TransactionKind kind,
  required String categoryId,
  required int minorUnits,
}) {
  return FinanceTransaction(
    id: id,
    userId: 'u1',
    accountId: 'a1',
    categoryId: categoryId,
    kind: kind,
    channel: PaymentChannel.digital,
    amount: Money.fromMinor(minorUnits),
    date: const LocalDate(2026, 12, 1),
  );
}

void main() {
  const engine = DeterministicInsightsEngine();
  final fixedNow = DateTime.utc(2026, 12, 25);

  test('returns empty state insight when there are no transactions', () {
    final insights = engine.generateInsights(
      transactions: const [],
      now: fixedNow,
    );
    expect(insights, hasLength(1));
    expect(insights.first.id, 'local-empty');
    expect(insights.first.source, InsightSource.localRuleBased);
    expect(insights.first.severity, InsightSeverity.info);
  });

  test(
    'computes savings rate summary and top category using exact Money math',
    () {
      final transactions = [
        _tx(
          id: 't1',
          kind: TransactionKind.income,
          categoryId: 'salary',
          minorUnits: 1000000, // 10,000.00 INR
        ),
        _tx(
          id: 't2',
          kind: TransactionKind.expense,
          categoryId: 'rent',
          minorUnits: 400000, // 4,000.00 INR
        ),
        _tx(
          id: 't3',
          kind: TransactionKind.expense,
          categoryId: 'food',
          minorUnits: 200000, // 2,000.00 INR
        ),
      ];

      final insights = engine.generateInsights(
        transactions: transactions,
        categoryNames: const {'rent': 'Rent', 'food': 'Food'},
        now: fixedNow,
      );

      final savings = insights.firstWhere(
        (i) => i.id == 'local-savings-summary',
      );
      expect(savings.source, InsightSource.localRuleBased);
      expect(savings.relatedAmount, Money.fromMinor(400000));
      expect(savings.message, contains('40%'));
      expect(savings.severity, InsightSeverity.info);

      final topCat = insights.firstWhere(
        (i) => i.id == 'local-top-category-rent',
      );
      expect(topCat.title, 'Top Category: Rent');
      expect(topCat.relatedAmount, Money.fromMinor(400000));
      expect(topCat.message, contains('66%'));
    },
  );

  test('detects unusual spending when a single expense is >= 2x average', () {
    final transactions = [
      _tx(
        id: 'e1',
        kind: TransactionKind.expense,
        categoryId: 'food',
        minorUnits: 10000,
      ),
      _tx(
        id: 'e2',
        kind: TransactionKind.expense,
        categoryId: 'food',
        minorUnits: 10000,
      ),
      _tx(
        id: 'e3',
        kind: TransactionKind.expense,
        categoryId: 'travel',
        minorUnits: 100000,
      ),
    ];

    final insights = engine.generateInsights(
      transactions: transactions,
      categoryNames: const {'food': 'Food', 'travel': 'Travel'},
      now: fixedNow,
    );

    final unusual = insights.firstWhere(
      (i) => i.id == 'local-unusual-spend-e3',
    );
    expect(unusual.severity, InsightSeverity.alert);
    expect(unusual.source, InsightSource.localRuleBased);
    expect(unusual.relatedAmount, Money.fromMinor(100000));
    expect(unusual.message, contains('Travel'));
  });

  test(
    'consent gate defaults to false and fails closed without calling delegate',
    () async {
      final fake = _FakeExternalInsightsProvider();
      final gated = ConsentGatedExternalInsightsProvider(delegate: fake);
      const defaultConsent = InsightsConsentState();

      expect(defaultConsent.externalProcessingConsented, isFalse);

      await expectLater(
        () => gated.generateInsights(
          transactions: const [],
          consent: defaultConsent,
        ),
        throwsA(isA<ExternalInsightsConsentException>()),
      );
      expect(fake.callCount, 0);

      final consented = defaultConsent.copyWith(
        externalProcessingConsented: true,
      );
      final result = await gated.generateInsights(
        transactions: const [],
        consent: consented,
      );
      expect(fake.callCount, 1);
      expect(result.first.source, InsightSource.externalAiWithConsent);
    },
  );
}
