import '../../../core/finance/clock.dart';
import '../../../core/finance/money.dart';

enum ProjectStatus { active, completed, archived }

class ClientRecord {
  const ClientRecord({
    required this.id,
    required this.userId,
    required this.name,
    this.email = '',
    this.phone = '',
    this.notes = '',
    this.isArchived = false,
  });

  final String id;
  final String userId;
  final String name;
  final String email;
  final String phone;
  final String notes;
  final bool isArchived;
}

class ProjectRecord {
  const ProjectRecord({
    required this.id,
    required this.userId,
    required this.clientId,
    required this.name,
    required this.contractValue,
    this.description = '',
    this.startDate,
    this.deadline,
    this.status = ProjectStatus.active,
  });

  final String id;
  final String userId;
  final String clientId;
  final String name;
  final Money contractValue;
  final String description;
  final LocalDate? startDate;
  final LocalDate? deadline;
  final ProjectStatus status;
}

class ProjectFinancialSummary {
  const ProjectFinancialSummary({
    required this.contractValue,
    required this.receivedIncome,
    required this.expenses,
    required this.outstandingAmount,
    required this.realizedProfit,
  });

  final Money contractValue;
  final Money receivedIncome;
  final Money expenses;
  final Money outstandingAmount;
  final Money realizedProfit;
}
