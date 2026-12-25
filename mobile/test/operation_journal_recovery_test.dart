import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/features/transactions/data/operation_journal.dart';

void main() {
  const keyA =
      '0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20';
  const keyB =
      '201f1e1d1c1b1a191817161514131211100f0e0d0c0b0a090807060504030201';

  late Directory tempDir;
  late File dbFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('valufi_op_journal_');
    dbFile = File(p.join(tempDir.path, 'operation_journal.sqlite'));
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('deterministic operation IDs prevent duplicate posting', () {
    final journal = EncryptedOperationJournal.open(file: dbFile, keyHex: keyA);
    addTearDown(journal.close);

    final opId1 = OperationJournalEntry.buildOperationId(
      kind: OperationKind.recurringOccurrence,
      targetId: 'rec_rent',
      discriminator: '2026-12',
    );
    final opId2 = OperationJournalEntry.buildOperationId(
      kind: OperationKind.recurringOccurrence,
      targetId: 'rec_rent',
      discriminator: '2026-12',
    );
    expect(opId1, equals(opId2));

    final first = journal.prepare(
      userId: 'user-a',
      operationId: opId1,
      kind: OperationKind.recurringOccurrence,
      targetId: 'rec_rent',
      amountMinor: 2500000,
    );
    final posted = journal.markPosted(userId: 'user-a', operationId: opId1);
    expect(posted.state, OperationState.posted);

    // Re-preparing with the same deterministic ID returns existing posted entry.
    final duplicate = journal.prepare(
      userId: 'user-a',
      operationId: opId2,
      kind: OperationKind.recurringOccurrence,
      targetId: 'rec_rent',
      amountMinor: 2500000,
    );
    expect(duplicate.operationId, equals(first.operationId));
    expect(duplicate.state, OperationState.posted);
    expect(journal.listIncomplete('user-a'), hasLength(1));

    var postCalls = 0;
    var finalizeCalls = 0;
    final reconciled = journal.reconcile(
      userId: 'user-a',
      postHandler: (_) {
        postCalls++;
        return true;
      },
      finalizeHandler: (_) => finalizeCalls++,
    );
    expect(postCalls, 0);
    expect(finalizeCalls, 1);
    expect(reconciled, hasLength(1));
    expect(reconciled.single.state, OperationState.finalized);
    expect(journal.listIncomplete('user-a'), isEmpty);
  });

  test('crash and reopen recovery progresses prepared -> posted -> finalized', () {
    final opId = OperationJournalEntry.buildOperationId(
      kind: OperationKind.pendingSettlement,
      targetId: 'pending_101',
    );

    // Session 1: prepare, simulate crash before post.
    final s1 = EncryptedOperationJournal.open(file: dbFile, keyHex: keyA);
    final prepared = s1.prepare(
      userId: 'user-a',
      operationId: opId,
      kind: OperationKind.pendingSettlement,
      targetId: 'pending_101',
      amountMinor: 125000,
      nowUtc: DateTime.utc(2026, 12, 25, 8, 0),
    );
    expect(prepared.state, OperationState.prepared);
    s1.close();

    // Session 2: reopen, verify prepared persisted, post, simulate crash before finalize.
    final s2 = EncryptedOperationJournal.open(file: dbFile, keyHex: keyA);
    final incompleteAfterReopen1 = s2.listIncomplete('user-a');
    expect(incompleteAfterReopen1, hasLength(1));
    expect(incompleteAfterReopen1.single.state, OperationState.prepared);
    s2.markPosted(
      userId: 'user-a',
      operationId: opId,
      nowUtc: DateTime.utc(2026, 12, 25, 8, 1),
    );
    s2.close();

    // Session 3: reopen, verify posted persisted, reconcile without re-posting.
    final s3 = EncryptedOperationJournal.open(file: dbFile, keyHex: keyA);
    addTearDown(s3.close);
    final incompleteAfterReopen2 = s3.listIncomplete('user-a');
    expect(incompleteAfterReopen2, hasLength(1));
    expect(incompleteAfterReopen2.single.state, OperationState.posted);

    var postCalls = 0;
    var finalizeCalls = 0;
    final done = s3.reconcile(
      userId: 'user-a',
      postHandler: (_) {
        postCalls++;
        return true;
      },
      finalizeHandler: (_) => finalizeCalls++,
      nowUtc: DateTime.utc(2026, 12, 25, 8, 2),
    );
    expect(postCalls, 0);
    expect(finalizeCalls, 1);
    expect(done.single.state, OperationState.finalized);
    expect(s3.listIncomplete('user-a'), isEmpty);
  });

  test('isolates entries strictly by userId', () {
    final journal = EncryptedOperationJournal.open(file: dbFile, keyHex: keyA);
    addTearDown(journal.close);

    final opId = OperationJournalEntry.buildOperationId(
      kind: OperationKind.emiPayment,
      targetId: 'emi_1',
      discriminator: 'inst_3',
    );
    journal.prepare(
      userId: 'user-b',
      operationId: opId,
      kind: OperationKind.emiPayment,
      targetId: 'emi_1',
      amountMinor: 500000,
    );

    expect(journal.listIncomplete('user-a'), isEmpty);
    expect(journal.getEntry(userId: 'user-a', operationId: opId), isNull);
    expect(
      () => journal.markPosted(userId: 'user-a', operationId: opId),
      throwsStateError,
    );

    final reconciledA = journal.reconcile(
      userId: 'user-a',
      postHandler: (_) => true,
      finalizeHandler: (_) {},
    );
    expect(reconciledA, isEmpty);
    expect(journal.listIncomplete('user-b'), hasLength(1));
  });

  test('rejects opening journal with wrong SQLCipher key', () {
    final journal = EncryptedOperationJournal.open(file: dbFile, keyHex: keyA);
    journal.prepare(
      userId: 'user-a',
      operationId: OperationJournalEntry.buildOperationId(
        kind: OperationKind.loanRepayment,
        targetId: 'loan_42',
      ),
      kind: OperationKind.loanRepayment,
      targetId: 'loan_42',
      amountMinor: 75000,
    );
    journal.close();

    expect(
      () => EncryptedOperationJournal.open(file: dbFile, keyHex: keyB),
      throwsA(
        isA<EncryptedStorageException>().having(
          (e) => e.code,
          'code',
          EncryptedStorageErrorCode.decryptionFailed,
        ),
      ),
    );
  });
}
