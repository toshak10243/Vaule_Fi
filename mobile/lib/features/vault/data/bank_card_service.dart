import '../../transactions/data/finance_repository.dart';
import '../domain/bank_card_models.dart';
import 'bank_card_repository.dart';

/// Application service enforcing canonical [FinanceRepository] account ownership
/// before persisting bank references or cards to [BankCardRepository].
class BankCardService {
  BankCardService({
    required FinanceRepository financeRepo,
    required BankCardRepository vaultRepo,
  }) : _financeRepo = financeRepo,
       _vaultRepo = vaultRepo;

  final FinanceRepository _financeRepo;
  final BankCardRepository _vaultRepo;

  void _requireOwnedAccount(String userId, String accountId) {
    final owns = _financeRepo
        .listAccounts(userId)
        .any((a) => a.id == accountId && !a.isArchived);
    if (!owns) {
      throw const VaultValidationException(
        'INVALID_ACCOUNT_LINK',
        'Linked account does not exist, is archived, or belongs to another user.',
      );
    }
  }

  void saveBankReference(BankAccountReference ref) {
    _requireOwnedAccount(ref.userId, ref.financeAccountId);
    _vaultRepo.saveBankReference(ref);
  }

  void saveCard(CardRecord card) {
    final linked = card.linkedAccountId;
    if (linked != null && linked.isNotEmpty) {
      _requireOwnedAccount(card.userId, linked);
    }
    _vaultRepo.saveCard(card);
  }

  void archiveBankReference(String userId, String id) =>
      _vaultRepo.archiveBankReference(userId, id);

  void archiveCard(String userId, String id) =>
      _vaultRepo.archiveCard(userId, id);
}
