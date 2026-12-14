import 'package:livekit_client/livekit_client.dart';

/// Identity prefix the server gives the voice agent in a room.
const String kLiveKitAgentIdentityPrefix = 'agent-';

/// Whether [p] is the voice agent (by kind, or by its identity prefix).
bool isLiveKitAgentParticipant(RemoteParticipant p) =>
    p.kind == ParticipantKind.AGENT ||
    p.identity.startsWith(kLiveKitAgentIdentityPrefix);

/// Whether [identity] names the voice agent in [room].
bool isLiveKitAgentIdentity(Room room, String identity) {
  if (identity.startsWith(kLiveKitAgentIdentityPrefix)) {
    return true;
  }
  final p = room.remoteParticipants[identity];
  return p != null && p.kind == ParticipantKind.AGENT;
}

/// Identities of the agents now in [room]: the only participants that may
/// receive the user's photos and location. Empty when no agent has joined.
List<String> liveKitAgentIdentities(Room room) => room.remoteParticipants.values
    .where(isLiveKitAgentParticipant)
    .map((p) => p.identity)
    .toList();
