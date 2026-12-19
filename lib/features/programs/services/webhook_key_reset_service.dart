import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/api_keys_repository.dart';
import 'package:noa/features/programs/models/personal_api_key.dart';

/// Gives the personal API key that webhooks share new secret text.
///
/// The server only shows a key's text when it is made, so a lost key is
/// rotated: the same key (same id) gets new text, every webhook on it keeps
/// working, and the old text stops working at once.
class WebhookKeyResetService {
  WebhookKeyResetService({required this._keys});

  final ApiKeysRepository _keys;

  /// The rotated key; [PersonalApiKey.apiKey] holds the new text, shown once.
  Future<PersonalApiKey> reset({required int keyId}) {
    return _keys.rotateKey(keyId);
  }
}

final webhookKeyResetServiceProvider = Provider<WebhookKeyResetService>((ref) {
  return WebhookKeyResetService(keys: ref.read(apiKeysRepositoryProvider));
});
