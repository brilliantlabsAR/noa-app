import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/repositories/devices_repository.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Records the register body; answers like the server.
class _RecordingApi implements ApiClient {
  String? path;
  Map<String, dynamic>? body;

  @override
  Future<ApiResponse<T>> post<T>(
    String path, {
    T Function(Map<String, dynamic>)? fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    this.path = path;
    body = Map<String, dynamic>.from(data! as Map);
    return ApiSuccess(fromJson!({'target_kind': 'fid'}));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    PackageInfo.setMockInitialValues(
      appName: 'Noa',
      packageName: 'xyz.brilliant.noa',
      version: '1.0.2',
      buildNumber: '121',
      buildSignature: '',
    );
  });

  test('the FID is sent as fid, never as fcm_token', () async {
    final api = _RecordingApi();
    await DevicesRepository(apiClient: api).registerFcmInstallationId(
      fid: 'cXk1Zm9vYmFyYmF6cXV4MQ',
      deviceId: 'device-1',
    );
    expect(api.path, ApiEndpoints.fcmRegister);
    expect(api.body!['fid'], 'cXk1Zm9vYmFyYmF6cXV4MQ');
    expect(api.body!.containsKey('fcm_token'), isFalse);
    expect(api.body!['device_id'], 'device-1');
    expect(api.body!['device_type'], isNotEmpty);
    expect(api.body!['app_build'], '121');
  });

  group('Android install id', () {
    test('made once, saved, then reused', () async {
      String? stored;
      var writes = 0;
      Future<String> resolve() => DevicesRepository.installId(
        read: () => stored,
        write: (id) async {
          stored = id;
          writes++;
        },
      );

      final first = await resolve();
      expect(first, matches(RegExp(r'^android-[0-9a-f]{32}$')));
      expect(stored, first);
      expect(await resolve(), first);
      expect(writes, 1);
    });

    test('two installs never share one (unlike the OS build id)', () async {
      final ids = <String>{};
      for (var i = 0; i < 50; i++) {
        ids.add(
          await DevicesRepository.installId(
            read: () => null,
            write: (_) async {},
          ),
        );
      }
      expect(ids, hasLength(50));
    });

    test('an empty saved value is replaced', () async {
      String? stored = '';
      final id = await DevicesRepository.installId(
        read: () => stored,
        write: (v) async => stored = v,
      );
      expect(id, isNotEmpty);
      expect(stored, id);
    });
  });
}
