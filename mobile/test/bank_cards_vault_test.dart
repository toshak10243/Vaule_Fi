import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/vault/data/bank_card_repository.dart';
import 'package:valufi_app/features/vault/domain/bank_card_models.dart';

void main() {
  test('validates last4 and IFSC and rejects full PAN/CVV-style values', () {
    expect(VaultValidation.validateLast4('1234'), '1234');
    expect(VaultValidation.maskLast4('1234'), '•••• 1234');
    expect(VaultValidation.validateOptionalIfsc('hdfc0001234'), 'HDFC0001234');
    expect(
      () => VaultValidation.validateLast4('4111111111111111'),
      throwsA(isA<VaultValidationException>()),
    );
    expect(
      () => VaultValidation.validateLast4('123'),
      throwsA(isA<VaultValidationException>()),
    );
    expect(
      () => VaultValidation.validateOptionalIfsc('INVALID'),
      throwsA(isA<VaultValidationException>()),
    );
  });

  test('isolates bank references and cards by user and supports archiving', () {
    final repo = InMemoryBankCardRepository();
    repo.saveBankReference(
      const BankAccountReference(
        id: 'b1',
        userId: 'u1',
        financeAccountId: 'acc-1',
        bankName: 'HDFC Bank',
        holderDisplayName: 'Aarav',
        accountType: 'savings',
        last4: '4321',
        ifsc: 'HDFC0000123',
      ),
    );
    repo.saveCard(
      const CardRecord(
        id: 'c1',
        userId: 'u1',
        linkedAccountId: 'acc-1',
        kind: CardKind.debit,
        nickname: 'Salary Debit',
        issuer: 'HDFC',
        network: 'Visa',
        last4: '9876',
      ),
    );

    expect(repo.listBankReferences('u1').single.maskedNumber, '•••• 4321');
    expect(repo.listBankReferences('u2'), isEmpty);
    expect(repo.listCards('u1').single.maskedNumber, '•••• 9876');
    expect(repo.listCards('u2'), isEmpty);

    // Cross-user overwrite rejected
    expect(
      () => repo.saveCard(
        const CardRecord(
          id: 'c1',
          userId: 'u2',
          kind: CardKind.credit,
          nickname: 'Hijack',
          issuer: 'X',
          network: 'Mastercard',
          last4: '1111',
        ),
      ),
      throwsA(isA<VaultValidationException>()),
    );

    repo.archiveBankReference('u1', 'b1');
    repo.archiveCard('u1', 'c1');
    expect(repo.listBankReferences('u1'), isEmpty);
    expect(repo.listBankReferences('u1', includeArchived: true), hasLength(1));
    expect(repo.listCards('u1'), isEmpty);
    expect(repo.listCards('u1', includeArchived: true), hasLength(1));
  });
}
