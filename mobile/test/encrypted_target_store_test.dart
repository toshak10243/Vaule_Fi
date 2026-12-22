import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/core/finance/money.dart';
import 'package:valufi_app/core/storage/encrypted_storage_errors.dart';
import 'package:valufi_app/features/targets/data/encrypted_target_store.dart';
import 'package:valufi_app/features/targets/domain/monthly_target_models.dart';

void main() {
  test(
    'EncryptedTargetStore persists across reopen, upserts, enforces key and isolation',
    () async {
      final dir = await Directory.systemTemp.createTemp('valufi_tgt_test_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final file = File('${dir.path}/targets.db');
      final key = '0123456789abcdef' * 4;
      final wrongKey = 'fedcba9876543210' * 4;

      final store = EncryptedTargetStore.open(file: file, keyHex: key);
      store.saveTarget(
        MonthlyIncomeTarget(
          userId: 'u1',
          year: 2026,
          month: 12,
          targetAmount: Money.fromMinor(500000),
        ),
      );
      store.saveTarget(
        MonthlyIncomeTarget(
          userId: 'u1',
          year: 2026,
          month: 12,
          targetAmount: Money.fromMinor(600000),
        ),
      );
      store.close();

      expect(
        () => EncryptedTargetStore.open(file: file, keyHex: wrongKey),
        throwsA(isA<EncryptedStorageException>()),
      );

      final reopened = EncryptedTargetStore.open(file: file, keyHex: key);
      addTearDown(reopened.close);
      expect(
        reopened.getTarget('u1', 2026, 12)?.targetAmount.minorUnits,
        600000,
      );
      expect(reopened.getTarget('u2', 2026, 12), isNull);
      expect(reopened.listTargets('u1').length, 1);
    },
  );
}
