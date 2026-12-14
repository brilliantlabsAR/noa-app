import 'package:noa/models/records/agent.dart';

/// Cached pref catalog for the current session (agents).
class PrefCatalogState {
  const PrefCatalogState({this.agents = const [], this.loaded = false});

  static const empty = PrefCatalogState();

  final List<AgentRecord> agents;

  /// True after a successful [PrefCatalog.ensureLoaded] for this login.
  final bool loaded;
}
