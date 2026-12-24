import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../security/presentation/app_lock_controller.dart';
import '../../transactions/presentation/finance_providers.dart';
import '../data/csv_statement_exporter.dart';

class CsvExportScreen extends ConsumerStatefulWidget {
  const CsvExportScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<CsvExportScreen> createState() => _CsvExportScreenState();
}

class _CsvExportScreenState extends ConsumerState<CsvExportScreen> {
  String? _preview;

  void _generatePreview() {
    final guard = ref.read(lockedAccessGuardProvider);
    guard.requireUnlocked();
    final repo = ref.read(financeRepositoryProvider);
    final csv = CsvStatementExporter(
      guard: guard,
    ).exportTransactions(repo: repo, userId: widget.userId);
    setState(() => _preview = csv);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('CSV Export')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Warning: Exported CSV files are plaintext. Share or store them securely.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _generatePreview,
              icon: const Icon(Icons.preview_outlined),
              label: const Text('Generate CSV Preview'),
            ),
            const SizedBox(height: 12),
            if (_preview != null)
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    _preview!,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
