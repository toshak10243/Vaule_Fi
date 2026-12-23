import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/vault/data/bank_card_repository.dart';
import 'package:valufi_app/features/vault/data/bank_card_service.dart';
import 'package:valufi_app/features/vault/domain/bank_card_models.dart';

void main() {
  test(
    'BankCardService requires credit cards to link only to user-owned non-archived creditCardLiability accounts',
    () {
      final financeRepo = InMemoryFinanceRepository();
      financeRepo.saveAccount(
        FinanceAccount(
          id: 'bank-u1',
          userId: 'u1',
          name: 'Primary Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.zero(),
        ),
      );
      financeRepo.saveAccount(
        FinanceAccount(
          id: 'cc-u1',
          userId: 'u1',
          name: 'Travel Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
        ),
      );
      financeRepo.saveAccount(
        FinanceAccount(
          id: 'cc-u2',
          userId: 'u2',
          name: 'Other User Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
        ),
      );
      financeRepo.saveAccount(
        FinanceAccount(
          id: 'cc-archived',
          userId: 'u1',
          name: 'Old Card',
          type: FinanceAccountType.creditCardLiability,
          openingBalance: Money.zero(),
          isArchived: true,
        ),
      );
      final vaultRepo = InMemoryBankCardRepository();
      final service = BankCardService(
        financeRepo: financeRepo,
        vaultRepo: vaultRepo,
      );

      // Valid user-owned active liability account succeeds
      service.saveCard(
        const CardRecord(
          id: 'c-ok',
          userId: 'u1',
          linkedAccountId: 'cc-u1',
          kind: CardKind.credit,
          nickname: 'Travel',
          issuer: 'HDFC',
          network: 'Visa',
          last4: '4321',
        ),
      );
      expect(vaultRepo.listCards('u1'), hasLength(1));

      // Bank account rejected for credit card
      expect(
        () => service.saveCard(
          const CardRecord(
            id: 'c-bank',
            userId: 'u1',
            linkedAccountId: 'bank-u1',
            kind: CardKind.credit,
            nickname: 'Bad',
            issuer: 'HDFC',
            network: 'Visa',
            last4: '1111',
          ),
        ),
        throwsA(
          isA<VaultValidationException>().having(
            (e) => e.code,
            'code',
            'INCOMPATIBLE_ACCOUNT_TYPE',
          ),
        ),
      );

      // Foreign, nonexistent, and archived liability accounts rejected
      for (final badId in ['cc-u2', 'missing', 'cc-archived']) {
        expect(
          () => service.saveCard(
            CardRecord(
              id: 'c-$badId',
              userId: 'u1',
              linkedAccountId: badId,
              kind: CardKind.credit,
              nickname: 'Bad',
              issuer: 'HDFC',
              network: 'Visa',
              last4: '2222',
            ),
          ),
          throwsA(
            isA<VaultValidationException>().having(
              (e) => e.code,
              'code',
              'INVALID_ACCOUNT_LINK',
            ),
          ),
        );
      }
    },
  );
}
