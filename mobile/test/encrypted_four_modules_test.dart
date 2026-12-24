import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/clock.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/features/budgets/data/encrypted_budget_goal_store.dart';
import 'package:valufi_app/features/budgets/domain/budget_goal_models.dart';
import 'package:valufi_app/features/clients_projects/data/encrypted_client_project_store.dart';
import 'package:valufi_app/features/clients_projects/domain/client_project_models.dart';
import 'package:valufi_app/features/pending_payments/data/encrypted_pending_payment_store.dart';
import 'package:valufi_app/features/pending_payments/domain/pending_payment_models.dart';
import 'package:valufi_app/features/recurring/data/encrypted_recurring_transaction_store.dart';
import 'package:valufi_app/features/recurring/domain/recurring_transaction_models.dart';
import 'package:valufi_app/features/security/data/locked_access_guard.dart';
import 'package:valufi_app/features/transactions/domain/finance_models.dart';

void main() {
  const keyHex =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  test(
    'all 4 SQLCipher stores persist across reopen, isolate users, and enforce LockedAccessGuard',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_4x_sqlcipher_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      var unlocked = true;
      final guard = LockedAccessGuard(
        isUnlocked: () => unlocked,
        currentGrant: () => null,
      );

      // 1. Budgets & Goals
      final bFile = File('${dir.path}/budgets.db');
      final b1 = EncryptedBudgetGoalStore.open(
        file: bFile,
        keyHex: keyHex,
        guard: guard,
      );
      b1.saveBudget(
        MonthlyBudget(
          id: 'b1',
          userId: 'u1',
          year: 2026,
          month: 12,
          limitAmount: Money.fromMinor(2000000),
        ),
      );
      b1.saveGoal(
        SavingsGoal(
          id: 'g1',
          userId: 'u1',
          name: 'Emergency',
          targetAmount: Money.fromMinor(5000000),
        ),
      );
      b1.close();
      final b2 = EncryptedBudgetGoalStore.open(
        file: bFile,
        keyHex: keyHex,
        guard: guard,
      );
      addTearDown(b2.close);
      expect(b2.listBudgets('u1'), hasLength(1));
      expect(b2.listBudgets('u2'), isEmpty);
      expect(b2.listGoals('u1'), hasLength(1));

      // 2. Pending Payments
      final pFile = File('${dir.path}/pending.db');
      final p1 = EncryptedPendingPaymentStore.open(
        file: pFile,
        keyHex: keyHex,
        guard: guard,
      );
      p1.savePayment(
        PendingPayment(
          id: 'pp1',
          userId: 'u1',
          kind: PendingPaymentKind.receivable,
          counterparty: 'Acme',
          originalAmount: Money.fromMinor(3000000),
          dueDate: LocalDate(2026, 12, 31),
        ),
      );
      p1.close();
      final p2 = EncryptedPendingPaymentStore.open(
        file: pFile,
        keyHex: keyHex,
        guard: guard,
      );
      addTearDown(p2.close);
      expect(p2.listPayments('u1'), hasLength(1));
      expect(p2.listPayments('u2'), isEmpty);

      // 3. Clients & Projects
      final cFile = File('${dir.path}/clients.db');
      final c1 = EncryptedClientProjectStore.open(
        file: cFile,
        keyHex: keyHex,
        guard: guard,
      );
      c1.saveClient(
        const ClientRecord(id: 'c1', userId: 'u1', name: 'Example Client'),
      );
      c1.saveProject(
        ProjectRecord(
          id: 'pr1',
          userId: 'u1',
          clientId: 'c1',
          name: 'Website',
          contractValue: Money.fromMinor(8000000),
        ),
      );
      c1.close();
      final c2 = EncryptedClientProjectStore.open(
        file: cFile,
        keyHex: keyHex,
        guard: guard,
      );
      addTearDown(c2.close);
      expect(c2.listClients('u1'), hasLength(1));
      expect(c2.listClients('u2'), isEmpty);
      expect(c2.listProjects('u1'), hasLength(1));

      // 4. Recurring Transactions
      final rFile = File('${dir.path}/recurring.db');
      final r1 = EncryptedRecurringTransactionStore.open(
        file: rFile,
        keyHex: keyHex,
        guard: guard,
      );
      r1.saveRule(
        RecurringRule(
          id: 'r1',
          userId: 'u1',
          accountId: 'bank-1',
          categoryId: 'cat-salary',
          kind: TransactionKind.income,
          channel: PaymentChannel.digital,
          amount: Money.fromMinor(5000000),
          frequency: RecurrenceFrequency.monthly,
          startDate: LocalDate(2026, 12, 1),
        ),
      );
      r1.close();
      final r2 = EncryptedRecurringTransactionStore.open(
        file: rFile,
        keyHex: keyHex,
        guard: guard,
      );
      addTearDown(r2.close);
      expect(r2.listRules('u1'), hasLength(1));
      expect(r2.listRules('u2'), isEmpty);

      // Lock app -> all 4 already-obtained store references must fail closed.
      unlocked = false;
      expect(() => b2.listBudgets('u1'), throwsA(isA<LockedAccessException>()));
      expect(
        () => p2.listPayments('u1'),
        throwsA(isA<LockedAccessException>()),
      );
      expect(() => c2.listClients('u1'), throwsA(isA<LockedAccessException>()));
      expect(() => r2.listRules('u1'), throwsA(isA<LockedAccessException>()));
    },
  );
}
