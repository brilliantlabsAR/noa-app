import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/services/agent_rpc_client.dart';

/// A language the cloud agent can both transcribe and speak.
@immutable
class CloudLanguage {
  const CloudLanguage({required this.code, required this.name});

  /// Primary subtag, e.g. `zh` — what `set_language` and the profile take.
  final String code;

  /// English name from the agent, e.g. `Chinese`.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is CloudLanguage && other.code == code && other.name == name;

  @override
  int get hashCode => Object.hash(code, name);
}

/// Languages in both the agent's `get_stt_languages` and `get_tts_languages`
/// replies (only those can be set), sorted by name. Empty when either reply
/// is a failure or not a language list.
@visibleForTesting
List<CloudLanguage> cloudLanguagesFromReplies(String stt, String tts) {
  final sttCodes = _languagesIn(stt).map((l) => l.code).toSet();
  final both = _languagesIn(tts).where((l) => sttCodes.contains(l.code));
  return both.toList()..sort((a, b) => a.name.compareTo(b.name));
}

List<CloudLanguage> _languagesIn(String reply) {
  if (AgentRpcClient.isFailure(reply)) {
    return const [];
  }
  try {
    final decoded = jsonDecode(reply);
    final languages = decoded is Map ? decoded['languages'] : null;
    if (languages is! List) {
      return const [];
    }
    return [
      for (final entry in languages)
        if (entry is Map && entry['code'] is String && entry['name'] is String)
          CloudLanguage(
            code: entry['code'] as String,
            name: entry['name'] as String,
          ),
    ];
  } catch (_) {
    return const [];
  }
}

/// Languages a cloud speech (hybrid) session can switch to. Asked of the
/// agent once a session is connected, since the lists change with its
/// speech providers; empty without one, or on a realtime assistant.
final cloudLanguagesProvider = FutureProvider.autoDispose<List<CloudLanguage>>((
  ref,
) async {
  final agentReady = ref.watch(
    liveKitControllerProvider.select(
      (s) => s.roomStatus == RoomConnectionStatus.connected && s.agent != null,
    ),
  );
  // Realtime assistants have no language methods to ask.
  if (!agentReady || VasCapability.realtimeAgentSession) {
    return const [];
  }
  final rpc = ref.read(agentRpcClientProvider.notifier);
  final stt = await rpc.getSttLanguages();
  final tts = await rpc.getTtsLanguages();
  return cloudLanguagesFromReplies(stt, tts);
});
