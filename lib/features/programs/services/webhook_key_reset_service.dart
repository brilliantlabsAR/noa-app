import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/api_keys_repository.dart';
import 'package:noa/core/api/repositories/program_webhooks_repository.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/models/personal_api_key.dart';

final _log = Logger('WebhookKeyResetService');

/// Outcome of [WebhookKeyResetService.reset].
class WebhookKeyResetResult {
  const WebhookKeyResetResult({
    required this.key,
    required this.movedCount,
    required this.failedCount,
    required this.oldKeyRevoked,
  });

  /// The new key. [PersonalApiKey.apiKey] holds the secret, returned only once.
  final PersonalApiKey key;

  /// Webhooks now pointing at [key].
  final int movedCount;

  /// Webhooks still on the old key because their update failed.
  final int failedCount;

  /// False when some webhooks could not be moved, so the old key stays live.
  final bool oldKeyRevoked;
}

/// Replaces a personal API key that webhooks share.
///
/// The server stores keys hashed and returns the secret only on create, and
/// caps how many unrevoked keys an account holds. So a lost key is replaced:
/// make a new key, move every webhook of the account that used the old one,
/// then revoke the old one. When the account is at its key limit the old key
/// is revoked first to free a slot.
class WebhookKeyResetService {
  WebhookKeyResetService({
    required this._keys,
    required this._webhooks,
    required this._programs,
  });

  static const String keyLimitErrorCode = 'api_key_limit_reached';

  final ApiKeysRepository _keys;
  final ProgramWebhooksRepository _webhooks;
  final ProgramsRepository _programs;

  Future<WebhookKeyResetResult> reset({
    required int oldKeyId,
    required String keyName,
  }) async {
    var oldRevoked = false;
    PersonalApiKey newKey;
    try {
      newKey = await _keys.createNamedKey(name: keyName);
    } on ApiException catch (e) {
      if (e.errorCode != keyLimitErrorCode) {
        rethrow;
      }
      _log.info('Key limit reached; revoking key $oldKeyId before create');
      await _keys.deleteKey(oldKeyId.toString());
      oldRevoked = true;
      newKey = await _keys.createNamedKey(name: keyName);
    }

    var moved = 0;
    var failed = 0;
    final programs = await _programs.listPrograms();
    for (final program in programs) {
      final programId = program['id']?.toString() ?? '';
      if (programId.isEmpty) {
        continue;
      }
      final rows = await _webhooks.listWebhooks(programId);
      for (final webhook in rows) {
        if (webhook.apiKey?.id != oldKeyId) {
          continue;
        }
        try {
          await _webhooks.patchWebhook(
            programId: programId,
            webhookId: webhook.id,
            apiKeyId: newKey.id,
          );
          moved++;
        } catch (e, st) {
          _log.warning('Could not move webhook ${webhook.id}: $e', e, st);
          failed++;
        }
      }
    }

    if (!oldRevoked && failed == 0) {
      await _keys.deleteKey(oldKeyId.toString());
      oldRevoked = true;
    }

    return WebhookKeyResetResult(
      key: newKey,
      movedCount: moved,
      failedCount: failed,
      oldKeyRevoked: oldRevoked,
    );
  }
}

final webhookKeyResetServiceProvider = Provider<WebhookKeyResetService>((ref) {
  return WebhookKeyResetService(
    keys: ref.read(apiKeysRepositoryProvider),
    webhooks: ref.read(programWebhooksRepositoryProvider),
    programs: ref.read(programsRepositoryProvider),
  );
});
