enum WorkspaceKind { personal, business }

class WorkspaceRecord {
  const WorkspaceRecord({
    required this.id,
    required this.userId,
    required this.name,
    required this.kind,
    this.isDefault = false,
  });

  final String id;
  final String userId;
  final String name;
  final WorkspaceKind kind;
  final bool isDefault;
}

class WorkspaceRegistry {
  final Map<String, WorkspaceRecord> _workspaces = {};

  void save(WorkspaceRecord ws) {
    _workspaces[ws.id] = ws;
  }

  List<WorkspaceRecord> listForUser(String userId) => _workspaces.values
      .where((w) => w.userId == userId)
      .toList(growable: false);

  WorkspaceRecord requireOwned(String userId, String workspaceId) {
    final ws = _workspaces[workspaceId];
    if (ws == null || ws.userId != userId) {
      throw StateError('Workspace not found for user.');
    }
    return ws;
  }
}
