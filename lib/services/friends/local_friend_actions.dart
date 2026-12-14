/// Friend requests this device acted on, so the server's `friend_request_accepted`
/// echo (worded for the requester) is not shown to the accepter as well.
abstract final class LocalFriendActions {
  static final Set<String> _acceptedHere = <String>{};

  static void noteAccepted(String requestId) {
    final id = requestId.trim();
    if (id.isNotEmpty) {
      _acceptedHere.add(id);
    }
  }

  static bool acceptedHere(String? requestId) {
    final id = requestId?.trim() ?? '';
    return id.isNotEmpty && _acceptedHere.contains(id);
  }
}
