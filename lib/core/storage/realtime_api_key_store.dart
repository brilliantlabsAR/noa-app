import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';

/// Encrypted on-device storage for the optional BYOK realtime voice API key.
class RealtimeApiKeyStore {
  RealtimeApiKeyStore(this._secureStorage);

  final SecureTokenStorage _secureStorage;

  Future<String?> read() async {
    final key = await _secureStorage.getRealtimeApiKey();
    if (key == null || key.isEmpty) {
      return null;
    }
    return key;
  }

  Future<void> save(String rawKey) async {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) {
      await clear();
      return;
    }
    await _secureStorage.saveRealtimeApiKey(trimmed);
  }

  Future<void> clear() async {
    await _secureStorage.clearRealtimeApiKey();
  }
}

final realtimeApiKeyStoreProvider = Provider<RealtimeApiKeyStore>((ref) {
  return RealtimeApiKeyStore(ref.read(secureTokenStorageProvider));
});

/// Classified BYOK key from secure storage — invalidate after save/clear in settings.
final savedRealtimeVoiceKeyKindProvider =
    FutureProvider<RealtimeVoiceProviderKeyKind>((ref) async {
      final key = await ref.read(realtimeApiKeyStoreProvider).read() ?? '';
      return classifyRealtimeVoiceProviderKey(key);
    });
