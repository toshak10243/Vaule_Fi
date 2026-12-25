import 'package:flutter_test/flutter_test.dart';
import 'package:valufi_app/features/workspaces/domain/workspace_models.dart';

void main() {
  test(
    'WorkspaceRegistry isolates personal and business workspaces by user',
    () {
      final registry = WorkspaceRegistry();
      registry.save(
        const WorkspaceRecord(
          id: 'ws-p',
          userId: 'u1',
          name: 'Personal',
          kind: WorkspaceKind.personal,
          isDefault: true,
        ),
      );
      registry.save(
        const WorkspaceRecord(
          id: 'ws-b',
          userId: 'u1',
          name: 'Studio',
          kind: WorkspaceKind.business,
        ),
      );

      expect(registry.listForUser('u1'), hasLength(2));
      expect(registry.listForUser('u2'), isEmpty);
      expect(registry.requireOwned('u1', 'ws-b').kind, WorkspaceKind.business);
      expect(() => registry.requireOwned('u2', 'ws-b'), throwsStateError);
    },
  );
}
