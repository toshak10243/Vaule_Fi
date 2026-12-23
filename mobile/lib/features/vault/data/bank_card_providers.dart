import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../transactions/presentation/finance_providers.dart';
import 'bank_card_repository.dart';
import 'bank_card_service.dart';

/// Canonical provider for bank account references & card metadata (last-4 only).
/// Overridden in `main.dart` with `EncryptedBankCardStore`.
final bankCardRepositoryProvider = Provider<BankCardRepository>(
  (ref) => InMemoryBankCardRepository(),
);

/// Ownership-enforcing service combining canonical [FinanceRepository] and
/// encrypted [BankCardRepository].
final bankCardServiceProvider = Provider<BankCardService>((ref) {
  return BankCardService(
    financeRepo: ref.watch(financeRepositoryProvider),
    vaultRepo: ref.watch(bankCardRepositoryProvider),
  );
});
