import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/vas_platform_model_settings.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');
  late Directory docs;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('speaker_id_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => docs.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await docs.delete(recursive: true);
  });

  File routeFile(String route, {String userId = 'u1'}) => File(
    '${docs.path}/'
    '${SpeakerIdConstants.enrollmentFileNameForUserRoute(userId, route)}',
  );

  File unownedRouteFile(String route) => File(
    '${docs.path}/${SpeakerIdConstants.enrollmentFileNameForRoute(route)}',
  );

  File legacyFile() =>
      File('${docs.path}/${SpeakerIdConstants.enrollmentFileName}');

  Future<void> writeLegacy({String? micRoute}) async {
    await legacyFile().writeAsString(
      jsonEncode({
        'version': 1,
        'model': ModelConstants.speakerIdEnginesPath,
        'platform': VasPlatformModelSettings.platformStamp,
        'phraseVersion': SpeakerIdConstants.calibrationPhraseVersion,
        'micRoute': ?micRoute,
        'embedding': [0.6, 0.8],
      }),
    );
  }

  test('Halo and phone keep separate profiles across mode switches', () async {
    final service = SpeakerIdService(userId: 'u1');
    await service.saveEnrollment([1.0, 0.0], glasslessPhone: false);
    await service.saveEnrollment([0.0, 1.0], glasslessPhone: true);

    await service.restoreEnrollment(glasslessPhone: false);
    expect(service.enrolledEmbedding, [1.0, 0.0]);
    expect(service.enrolledMicRoute, SpeakerIdConstants.micRouteHalo);

    await service.restoreEnrollment(glasslessPhone: true);
    expect(service.enrolledEmbedding, [0.0, 1.0]);
    expect(service.enrolledMicRoute, SpeakerIdConstants.micRoutePhone);
  });

  test('phone with only a Halo profile is not enrolled', () async {
    final service = SpeakerIdService(userId: 'u1');
    await service.saveEnrollment([1.0, 0.0], glasslessPhone: false);

    await service.restoreEnrollment(glasslessPhone: true);
    expect(service.isEnrolled, isFalse);

    await service.restoreEnrollment(glasslessPhone: false);
    expect(service.enrolledEmbedding, [1.0, 0.0]);
  });

  test('profiles saved without an account are removed, not adopted', () async {
    await writeLegacy(micRoute: SpeakerIdConstants.micRoutePhone);
    await unownedRouteFile(SpeakerIdConstants.micRouteHalo)
        .writeAsString(await legacyFile().readAsString());
    final service = SpeakerIdService(userId: 'u1');

    await service.restoreEnrollment(glasslessPhone: false);
    expect(service.isEnrolled, isFalse);
    expect(legacyFile().existsSync(), isFalse);
    expect(
      unownedRouteFile(SpeakerIdConstants.micRouteHalo).existsSync(),
      isFalse,
    );
  });

  test(
    'a new account on the same phone does not get the old profile',
    () async {
      final first = SpeakerIdService(userId: 'u1');
      await first.saveEnrollment([1.0, 0.0], glasslessPhone: false);

      final second = SpeakerIdService(userId: 'u2');
      await second.restoreEnrollment(glasslessPhone: false);
      expect(second.isEnrolled, isFalse);

      // Switching back keeps the first account's profile.
      final again = SpeakerIdService(userId: 'u1');
      await again.restoreEnrollment(glasslessPhone: false);
      expect(again.enrolledEmbedding, [1.0, 0.0]);
    },
  );

  test('signed out: nothing is saved to disk', () async {
    final service = SpeakerIdService();
    await service.saveEnrollment([1.0, 0.0], glasslessPhone: false);
    expect(docs.listSync(), isEmpty);
  });

  test('clear removes only this mic unless allRoutes', () async {
    final service = SpeakerIdService(userId: 'u1');
    await service.saveEnrollment([1.0, 0.0], glasslessPhone: false);
    await service.saveEnrollment([0.0, 1.0], glasslessPhone: true);

    await service.clearEnrollment();
    expect(routeFile(SpeakerIdConstants.micRoutePhone).existsSync(), isFalse);
    expect(routeFile(SpeakerIdConstants.micRouteHalo).existsSync(), isTrue);

    await service.clearEnrollment(allRoutes: true);
    expect(routeFile(SpeakerIdConstants.micRouteHalo).existsSync(), isFalse);
  });
}
