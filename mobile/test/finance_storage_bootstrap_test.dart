import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/core/storage/finance_storage_bootstrap.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';
import 'package:valufi_app/features/targets/domain/monthly_target_models.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

class _InMemoryKeyStore implements SecureKeyStore {
  final Map<String, String> _values = {};

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

void main() {
  test(
    'FinanceStorageBootstrap initializes, reopens, and fails closed on missing key',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_boot_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final keyStore = _InMemoryKeyStore();
      final bootstrap = FinanceStorageBootstrap(
        keyStore: keyStore,
        directory: dir,
      );

      // First launch creates key and opens both encrypted SQLCipher stores.
      final session1 = await bootstrap.openSession();
      session1.financeStore.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Salary Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(250000),
        ),
      );
      session1.targetStore.saveTarget(
        MonthlyIncomeTarget(
          userId: 'u1',
          year: 2026,
          month: 12,
          targetAmount: Money.fromMinor(500000),
        ),
      );
      session1.close();
      expect(session1.isClosed, isTrue);

      // Second launch reopens persisted encrypted records.
      final session2 = await bootstrap.openSession();
      expect(
        session2.financeStore
            .calculateAccountBalance('u1', 'bank-1')
            .minorUnits,
        250000,
      );
      expect(
        session2.targetStore.getTarget('u1', 2026, 12)?.targetAmount.minorUnits,
        500000,
      );
      session2.close();

      // Missing key for existing encrypted databases MUST fail closed.
      final emptyKeyStore = _InMemoryKeyStore();
      final missingKeyBootstrap = FinanceStorageBootstrap(
        keyStore: emptyKeyStore,
        directory: dir,
      );
      await expectLater(
        missingKeyBootstrap.openSession,
        throwsA(isA<EncryptedStorageException>()),
      );
    },
  );
}
