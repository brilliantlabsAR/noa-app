import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/api_keys_repository.dart';
import 'package:noa/core/api/repositories/program_webhooks_repository.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/models/personal_api_key.dart';
import 'package:noa/features/programs/models/program_webhook.dart';
import 'package:noa/features/programs/services/webhook_key_reset_service.dart';

class _FakeKeys implements ApiKeysRepository {
  _FakeKeys({this.atLimit = false});

  bool atLimit;
  final List<String> calls = [];

  @override
  Future<PersonalApiKey> createNamedKey({required String name}) async {
    calls.add('create');
    if (atLimit) {
      throw const ApiException(
        type: ApiExceptionType.validation,
        message: 'limit',
        statusCode: 422,
        errorCode: WebhookKeyResetService.keyLimitErrorCode,
      );
    }
    return PersonalApiKey(id: 20, name: name, prefix: 'noa_new', apiKey: 'S');
  }

  @override
  Future<void> deleteKey(String keyId) async {
    calls.add('revoke $keyId');
    atLimit = false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWebhooks implements ProgramWebhooksRepository {
  _FakeWebhooks(this.byProgram, {this.failIds = const {}});

  final Map<String, List<ProgramWebhook>> byProgram;
  final Set<String> failIds;
  final List<String> patched = [];

  @override
  Future<List<ProgramWebhook>> listWebhooks(String programId) async =>
      byProgram[programId] ?? const [];

  @override
  Future<ProgramWebhook> patchWebhook({
    required String programId,
    required String webhookId,
    String? name,
    bool? enabled,
    int? apiKeyId,
  }) async {
    if (failIds.contains(webhookId)) {
      throw ApiException.server();
    }
    patched.add('$webhookId->$apiKeyId');
    return _hook(webhookId, programId, apiKeyId ?? 0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePrograms implements ProgramsRepository {
  _FakePrograms(this.ids);

  final List<String> ids;

  @override
  Future<List<Map<String, dynamic>>> listPrograms() async => [
    for (final id in ids) {'id': id},
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProgramWebhook _hook(String id, String programId, int keyId) => ProgramWebhook(
  id: id,
  name: id,
  programId: programId,
  nodeId: 'n-$id',
  enabled: true,
  webhookUrl: 'https://example.test/$id',
  apiKey: ProgramWebhookApiKey(id: keyId, name: 'k', prefix: 'noa_old'),
);

void main() {
  test(
    'moves every webhook on the old key across programs, then revokes',
    () async {
      final keys = _FakeKeys();
      final webhooks = _FakeWebhooks({
        'p1': [_hook('a', 'p1', 7), _hook('b', 'p1', 9)],
        'p2': [_hook('c', 'p2', 7)],
      });
      final service = WebhookKeyResetService(
        keys: keys,
        webhooks: webhooks,
        programs: _FakePrograms(['p1', 'p2']),
      );

      final result = await service.reset(
        oldKeyId: 7,
        keyName: 'Mini-app webhook',
      );

      expect(result.key.apiKey, 'S');
      expect(result.movedCount, 2);
      expect(result.failedCount, 0);
      expect(result.oldKeyRevoked, isTrue);
      expect(webhooks.patched, ['a->20', 'c->20']);
      expect(keys.calls, ['create', 'revoke 7']);
    },
  );

  test('at the key limit, revokes the old key first to free a slot', () async {
    final keys = _FakeKeys(atLimit: true);
    final service = WebhookKeyResetService(
      keys: keys,
      webhooks: _FakeWebhooks({
        'p1': [_hook('a', 'p1', 7)],
      }),
      programs: _FakePrograms(['p1']),
    );

    final result = await service.reset(oldKeyId: 7, keyName: 'k');

    expect(keys.calls, ['create', 'revoke 7', 'create']);
    expect(result.movedCount, 1);
    expect(result.oldKeyRevoked, isTrue);
  });

  test('keeps the old key when a webhook could not move', () async {
    final keys = _FakeKeys();
    final service = WebhookKeyResetService(
      keys: keys,
      webhooks: _FakeWebhooks(
        {
          'p1': [_hook('a', 'p1', 7), _hook('b', 'p1', 7)],
        },
        failIds: {'b'},
      ),
      programs: _FakePrograms(['p1']),
    );

    final result = await service.reset(oldKeyId: 7, keyName: 'k');

    expect(result.movedCount, 1);
    expect(result.failedCount, 1);
    expect(result.oldKeyRevoked, isFalse);
    expect(keys.calls, ['create']);
  });

  test('other create errors are not swallowed', () async {
    final service = WebhookKeyResetService(
      keys: _ThrowingKeys(),
      webhooks: _FakeWebhooks(const {}),
      programs: _FakePrograms(const []),
    );

    expect(
      () => service.reset(oldKeyId: 7, keyName: 'k'),
      throwsA(isA<ApiException>()),
    );
  });
}

class _ThrowingKeys extends _FakeKeys {
  @override
  Future<PersonalApiKey> createNamedKey({required String name}) async {
    throw ApiException.forbidden();
  }
}
