import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/vault/data/bank_card_repository.dart';
import 'package:valufi_app/features/vault/data/bank_card_service.dart';
import 'package:valufi_app/features/vault/domain/bank_card_models.dart';

void main() {
  test(
    'BankCardService enforces canonical account ownership and rejects foreign/nonexistent accounts',
    () {
      final financeRepo = InMemoryFinanceRepository();
      financeRepo.saveAccount(
        FinanceAccount(
          id: 'acc-u1',
          userId: 'u1',
          name: 'Primary',
          type: FinanceAccountType.bank,
          openingBalance: Money.zero(),
        ),
      );
      financeRepo.saveAccount(
        FinanceAccount(
          id: 'acc-u2',
          userId: 'u2',
          name: 'Other',
          type: FinanceAccountType.bank,
          openingBalance: Money.zero(),
        ),
      );
      final vaultRepo = InMemoryBankCardRepository();
      final service = BankCardService(
        financeRepo: financeRepo,
        vaultRepo: vaultRepo,
      );

      // Valid owned account succeeds
      service.saveBankReference(
        const BankAccountReference(
          id: 'b1',
          userId: 'u1',
          financeAccountId: 'acc-u1',
          bankName: 'HDFC',
          holderDisplayName: 'Aarav',
          accountType: 'savings',
          last4: '4321',
        ),
      );
      expect(vaultRepo.listBankReferences('u1'), hasLength(1));

      // Foreign-user account rejected
      expect(
        () => service.saveBankReference(
          const BankAccountReference(
            id: 'b2',
            userId: 'u1',
            financeAccountId: 'acc-u2',
            bankName: 'ICICI',
            holderDisplayName: 'Aarav',
            accountType: 'savings',
            last4: '1111',
          ),
        ),
        throwsA(isA<VaultValidationException>()),
      );

      // Nonexistent account rejected
      expect(
        () => service.saveCard(
          const CardRecord(
            id: 'c1',
            userId: 'u1',
            linkedAccountId: 'acc-missing',
            kind: CardKind.debit,
            nickname: 'Ghost',
            issuer: 'X',
            network: 'Visa',
            last4: '2222',
          ),
        ),
        throwsA(isA<VaultValidationException>()),
      );

      expect(vaultRepo.listBankReferences('u1'), hasLength(1));
      expect(vaultRepo.listCards('u1'), isEmpty);
    },
  );
}
