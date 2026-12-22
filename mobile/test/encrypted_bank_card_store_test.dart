import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/features/vault/data/encrypted_bank_card_store.dart';
import 'package:valufi_app/features/vault/domain/bank_card_models.dart';

void main() {
  test(
    'EncryptedBankCardStore persists across reopen, rejects wrong key, and isolates users',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_vault_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbFile = File('${dir.path}/vault.db');
      const keyHex =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      const wrongKey =
          'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

      final store1 = EncryptedBankCardStore.open(file: dbFile, keyHex: keyHex);
      store1.saveBankReference(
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
      store1.saveCard(
        const CardRecord(
          id: 'c1',
          userId: 'u1',
          linkedAccountId: 'acc-1',
          kind: CardKind.credit,
          nickname: 'Travel Card',
          issuer: 'ICICI',
          network: 'Visa',
          last4: '8765',
        ),
      );
      store1.close();

      // Wrong key must fail closed
      expect(
        () => EncryptedBankCardStore.open(file: dbFile, keyHex: wrongKey),
        throwsA(isA<EncryptedStorageException>()),
      );

      // Reopen with valid key and verify persistence + user isolation
      final store2 = EncryptedBankCardStore.open(file: dbFile, keyHex: keyHex);
      addTearDown(store2.close);
      expect(store2.listBankReferences('u1').single.maskedNumber, '•••• 4321');
      expect(store2.listBankReferences('u2'), isEmpty);
      expect(store2.listCards('u1').single.maskedNumber, '•••• 8765');
      expect(store2.listCards('u2'), isEmpty);

      // Archive preserves record with includeArchived: true
      store2.archiveCard('u1', 'c1');
      expect(store2.listCards('u1'), isEmpty);
      expect(store2.listCards('u1', includeArchived: true), hasLength(1));
    },
  );
}
