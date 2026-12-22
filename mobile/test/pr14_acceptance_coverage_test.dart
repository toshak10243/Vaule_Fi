import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/core/storage/finance_session_provider.dart';
import 'package:valufi_app/features/auth/domain/auth_state.dart';
import 'package:valufi_app/features/auth/presentation/auth_controller.dart';
import 'package:valufi_app/features/transactions/data/encrypted_finance_store.dart';
import 'package:valufi_app/features/transactions/data/finance_repository.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';
import 'package:valufi_app/features/transactions/presentation/finance_providers.dart';

void main() {
  test(
    'previous-schema encrypted database migrates cleanly preserving existing records',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_mig_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}/finance.db');
      final key = '0123456789abcdef' * 4;

      // Create legacy encrypted DB WITHOUT is_archived column.
      final legacy = raw_sqlite.sqlite3.open(file.path);
      legacy.execute("PRAGMA key = \"x'$key'\";");
      legacy.execute('''
        CREATE TABLE finance_accounts (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          name TEXT NOT NULL,
          type TEXT NOT NULL,
          currency TEXT NOT NULL,
          opening_minor_units INTEGER NOT NULL
        );
        INSERT INTO finance_accounts VALUES ('acc-legacy', 'u1', 'Old Bank', 'bank', 'INR', 750000);
      ''');
      legacy.close();

      // Open with EncryptedFinanceStore — triggers additive migration.
      final migrated = EncryptedFinanceStore.open(file: file, keyHex: key);
      addTearDown(migrated.close);

      final accounts = migrated.listAccounts('u1');
      expect(accounts.length, 1);
      expect(accounts.single.name, 'Old Bank');
      expect(accounts.single.openingBalance.minorUnits, 750000);
      expect(accounts.single.isArchived, isFalse);
    },
  );

  test(
    'injected SQLCipher failure during transfer editing rolls back cleanly',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_rb_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}/finance.db');
      final key = '0123456789abcdef' * 4;

      final store = EncryptedFinanceStore.open(file: file, keyHex: key);
      store.saveAccount(
        FinanceAccount(
          id: 'bank-1',
          userId: 'u1',
          name: 'Bank',
          type: FinanceAccountType.bank,
          openingBalance: Money.fromMinor(100000),
        ),
      );
      store.saveAccount(
        FinanceAccount(
          id: 'cash-1',
          userId: 'u1',
          name: 'Cash',
          type: FinanceAccountType.cashWallet,
          openingBalance: Money.zero(),
        ),
      );
      store.saveTransaction(
        FinanceTransaction(
          id: 'trf-1',
          userId: 'u1',
          accountId: 'bank-1',
          destinationAccountId: 'cash-1',
          categoryId: 'cat-trf',
          kind: TransactionKind.transfer,
          channel: PaymentChannel.cash,
          amount: Money.fromMinor(20000),
          date: LocalDate(2026, 12, 10),
        ),
      );
      store.close();

      // Inject BEFORE UPDATE trigger to force failure during transfer edit.
      final db = raw_sqlite.sqlite3.open(file.path);
      db.execute("PRAGMA key = \"x'$key'\";");
      db.execute('''
        CREATE TRIGGER fail_tx_update BEFORE UPDATE ON finance_transactions
        BEGIN SELECT RAISE(ABORT, 'injected_failure'); END;
      ''');
      db.close();

      final reopened = EncryptedFinanceStore.open(file: file, keyHex: key);
      addTearDown(reopened.close);
      expect(
        () => reopened.saveTransaction(
          FinanceTransaction(
            id: 'trf-1',
            userId: 'u1',
            accountId: 'bank-1',
            destinationAccountId: 'cash-1',
            categoryId: 'cat-trf',
            kind: TransactionKind.transfer,
            channel: PaymentChannel.cash,
            amount: Money.fromMinor(99999),
            date: LocalDate(2026, 12, 10),
          ),
        ),
        throwsA(isA<raw_sqlite.SqliteException>()),
      );

      // Original transfer and balances MUST remain intact after rollback.
      expect(
        reopened.calculateAccountBalance('u1', 'bank-1').minorUnits,
        80000,
      );
      expect(
        reopened.calculateAccountBalance('u1', 'cash-1').minorUnits,
        20000,
      );
    },
  );

  test(
    'delayed asynchronous result after logout cannot leak previous user cashflow',
    () async {
      final repo = InMemoryFinanceRepository();
      final container = ProviderContainer(
        overrides: [financeRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      container
          .read(authControllerProvider.notifier)
          .setAuthenticated(
            AuthSessionSummary(
              userId: 'u1',
              sessionId: 's1',
              deviceId: 'd1',
              accessExpiresAt: DateTime.utc(2027, 1, 1),
            ),
          );

      // Simulate in-flight async work completing after logout & switch to u2.
      final pending = Future<void>.delayed(
        const Duration(milliseconds: 20),
        () {
          repo.saveTransaction(
            FinanceTransaction(
              id: 'tx-stale',
              userId: 'u1',
              accountId: 'bank-1',
              categoryId: 'cat-income',
              kind: TransactionKind.income,
              channel: PaymentChannel.digital,
              amount: Money.fromMinor(50000),
              date: LocalDate(2026, 12, 10),
            ),
          );
        },
      );

      container.read(authControllerProvider.notifier).logout();
      container
          .read(authControllerProvider.notifier)
          .setAuthenticated(
            AuthSessionSummary(
              userId: 'u2',
              sessionId: 's2',
              deviceId: 'd2',
              accessExpiresAt: DateTime.utc(2027, 1, 1),
            ),
          );

      await pending;
      container.read(financeRevisionProvider.notifier).bump();

      expect(container.read(liveMonthlyCashflowProvider).incomes, isEmpty);
    },
  );
}
