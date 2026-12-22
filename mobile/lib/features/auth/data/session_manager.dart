/// Single-flight refresh coordinator preventing concurrent token rotation races.
/// Because ValuFi's Go backend revokes the entire refresh token family on replay,
/// all concurrent 401 callers MUST share a single in-flight refresh Future.
class SessionManager {
  SessionManager({required Future<String?> Function() onRefresh})
    : _onRefresh = onRefresh;

  final Future<String?> Function() _onRefresh;
  String? _accessToken;
  Future<String?>? _inFlightRefresh;

  String? get accessToken => _accessToken;

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  /// Shares a single in-flight refresh call across concurrent callers.
  Future<String?> refreshAccessToken() {
    final existing = _inFlightRefresh;
    if (existing != null) return existing;

    final future = _onRefresh()
        .then((newToken) {
          _accessToken = newToken;
          return newToken;
        })
        .whenComplete(() {
          _inFlightRefresh = null;
        });
    _inFlightRefresh = future;
    return future;
  }

  void clear() {
    _accessToken = null;
    _inFlightRefresh = null;
  }
}
