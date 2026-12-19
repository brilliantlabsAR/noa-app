import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/api_keys_repository.dart';
import 'package:noa/features/programs/models/personal_api_key.dart';
import 'package:noa/features/programs/services/webhook_key_reset_service.dart';

/// Rotates key 7 only, as the server does for the user's own live key.
class _FakeKeys implements ApiKeysRepository {
  final rotated = <int>[];

  @override
  Future<PersonalApiKey> rotateKey(int id) async {
    rotated.add(id);
    if (id != 7) {
      throw const ApiException(
        type: ApiExceptionType.notFound,
        message: 'Not found.',
        statusCode: 404,
        errorCode: 'api_key_not_found',
      );
    }
    return PersonalApiKey.fromJson({
      'id': 7,
      'name': 'Mini-app webhook',
      'prefix': 'noa_AbCd',
      'created_at': '2026-12-01T00:00:00Z',
      'last_used_at': null,
      'api_key': 'noa_AbCdNewSecret',
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('one rotate call: same key id, new text shown once', () async {
    final keys = _FakeKeys();
    final key = await WebhookKeyResetService(keys: keys).reset(keyId: 7);

    expect(keys.rotated, [7]);
    expect(key.id, 7);
    expect(key.apiKey, 'noa_AbCdNewSecret');
    expect(key.prefix, 'noa_AbCd');
    expect(key.lastUsedAt, isNull);
  });

  test('a key that is not the user\'s or is revoked is an error', () {
    expect(
      () => WebhookKeyResetService(keys: _FakeKeys()).reset(keyId: 9),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 404),
      ),
    );
  });
}
