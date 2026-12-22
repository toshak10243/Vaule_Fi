import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/core/storage/finance_session_provider.dart';
import 'package:valufi_app/core/storage/finance_storage_bootstrap.dart';
import 'package:valufi_app/core/storage/secure_key_store.dart';
import 'package:valufi_app/features/auth/domain/auth_state.dart';
import 'package:valufi_app/features/auth/presentation/auth_controller.dart';
import 'package:valufi_app/features/targets/presentation/target_providers.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';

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
    'logout clears visible financial state, isolates u2, and restores u1 after close/reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_lc_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final keyStore = _InMemoryKeyStore();
      final bootstrap = FinanceStorageBootstrap(
        keyStore: keyStore,
        directory: dir,
      );
      final session1 = await bootstrap.openSession();

      final container1 = ProviderContainer(
        overrides: [
          financeRepositoryProvider.overrideWithValue(session1.financeStore),
          targetRepositoryProvider.overrideWithValue(session1.targetStore),
        ],
      );

      // u1 logs in and records encrypted income.
      container1
          .read(authControllerProvider.notifier)
          .setAuthenticated(
            AuthSessionSummary(
              userId: 'u1',
              sessionId: 's1',
              deviceId: 'd1',
              accessExpiresAt: DateTime.utc(2027, 1, 1),
            ),
          );
      session1.financeStore.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Main Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(100000),
        ),
      );
      session1.financeStore.saveTransaction(
        FinanceTransaction(
          id: 'tx-1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-income',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(50000),
          date: LocalDate(2026, 12, 15),
        ),
      );
      container1.read(financeRevisionProvider.notifier).bump();
      expect(container1.read(liveMonthlyCashflowProvider).incomes.length, 1);

      // Logout clears visible financial state immediately.
      container1.read(authControllerProvider.notifier).logout();
      expect(container1.read(liveMonthlyCashflowProvider).incomes, isEmpty);

      // u2 logs in and cannot see u1 records.
      container1
          .read(authControllerProvider.notifier)
          .setAuthenticated(
            AuthSessionSummary(
              userId: 'u2',
              sessionId: 's2',
              deviceId: 'd2',
              accessExpiresAt: DateTime.utc(2027, 1, 1),
            ),
          );
      expect(container1.read(liveMonthlyCashflowProvider).incomes, isEmpty);
      expect(session1.financeStore.listAccounts('u2'), isEmpty);

      container1.dispose();
      session1.close();

      // Reopen encrypted session and authenticate back as u1.
      final session2 = await bootstrap.openSession();
      final container2 = ProviderContainer(
        overrides: [
          financeRepositoryProvider.overrideWithValue(session2.financeStore),
          targetRepositoryProvider.overrideWithValue(session2.targetStore),
        ],
      );
      addTearDown(() {
        container2.dispose();
        session2.close();
      });

      container2
          .read(authControllerProvider.notifier)
          .setAuthenticated(
            AuthSessionSummary(
              userId: 'u1',
              sessionId: 's3',
              deviceId: 'd1',
              accessExpiresAt: DateTime.utc(2027, 1, 1),
            ),
          );
      expect(container2.read(liveMonthlyCashflowProvider).incomes.length, 1);
      expect(
        session2.financeStore
            .calculateAccountBalance('u1', 'bank-1')
            .minorUnits,
        150000,
      );
    },
  );
}
