import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/storage_space.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/on_device_model_issue.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';
import 'package:noa/features/ai_models/services/model_storage_planner.dart';

void main() {
  // The voice model follows the saved language; tests have no storage.
  setUp(() => TtsEngine.savedLanguageOverride = 'english');
  tearDown(() => TtsEngine.savedLanguageOverride = null);

  // Model sizes are binary MB; what the user reads is decimal, as phone
  // settings show it.
  const mb = 1024 * 1024;
  const gb = 1024 * mb;
  const dmb = 1000 * 1000;

  group('sizes and what a download needs', () {
    test('one phone downloads its own build: Android vs iPhone', () {
      expect(ModelStoragePlanner.sizeMb(ModelId.whisper, ios: false), 330);
      expect(ModelStoragePlanner.sizeMb(ModelId.whisper, ios: true), 407);
    });

    test('English (Phonon) voice is small, other languages bigger', () {
      expect(
        ModelStoragePlanner.sizeMb(
          ModelId.tts,
          ios: false,
          ttsModelName: 'tts_phonon_en',
        ),
        63,
      );
      expect(
        ModelStoragePlanner.sizeMb(
          ModelId.tts,
          ios: false,
          ttsModelName: 'tts_pocket_el',
        ),
        164,
      );
    });

    test('nothing missing needs nothing', () {
      expect(ModelStoragePlanner.neededBytes(const []), 0);
    });

    test('twice the download (unpack / compile) plus room for the phone', () {
      final needed = ModelStoragePlanner.neededBytes(const [
        ModelId.whisper,
      ], ios: false);
      expect(needed, 330 * 2 * mb + ModelStoragePlanner.marginBytes);
    });

    test('tiny listening models skip the phone margin', () {
      // Refusing them would leave no voice at all, cloud voice included.
      expect(
        ModelStoragePlanner.neededBytes(const [ModelId.vad], ios: false),
        2 * mb,
      );
      expect(
        ModelStoragePlanner.neededBytes(const [
          ModelId.vad,
          ModelId.whisper,
        ], ios: false),
        (1 + 330) * 2 * mb + ModelStoragePlanner.marginBytes,
      );
    });

    test('the same model twice counts once', () {
      expect(
        ModelStoragePlanner.neededBytes(const [
          ModelId.vad,
          ModelId.vad,
        ], ios: false),
        ModelStoragePlanner.neededBytes(const [ModelId.vad], ios: false),
      );
    });

    test('Android on-device voice (English) needs about 1.4 GB', () {
      final needed = ModelStoragePlanner.neededBytes(
        kVasSpeechGateModelIds,
        ios: false,
        ttsModelName: 'tts_phonon_en',
      );
      expect(StorageSpace.format(needed), '1.4 GB');
    });
  });

  group('fits', () {
    test('free space unknown never blocks', () {
      expect(
        ModelStoragePlanner.fits(freeBytes: null, neededBytes: 5 * gb),
        isTrue,
      );
    });

    test('nothing to download always fits', () {
      expect(ModelStoragePlanner.fits(freeBytes: 0, neededBytes: 0), isTrue);
    });

    test('enough room fits, too little does not', () {
      expect(
        ModelStoragePlanner.fits(freeBytes: 2 * gb, neededBytes: gb),
        isTrue,
      );
      expect(
        ModelStoragePlanner.fits(freeBytes: gb - 1, neededBytes: gb),
        isFalse,
      );
    });
  });

  group('messages', () {
    test('iPhone says where iPhone Storage is; Android says free up', () {
      final ios = ModelStoragePlanner.shortMessage(
        neededBytes: 1200 * dmb,
        freeBytes: 600 * dmb,
        ios: true,
      );
      final android = ModelStoragePlanner.shortMessage(
        neededBytes: 1200 * dmb,
        freeBytes: 600 * dmb,
        ios: false,
      );
      expect(ios, startsWith(ModelStoragePlanner.messagePrefix));
      expect(ios, contains('Settings → General → iPhone Storage'));
      expect(android, contains('Free up some space'));
      expect(android, contains('1.2 GB'));
      expect(android, contains('600 MB'));
    });

    test('the exception text never carries byte counts (crash reports)', () {
      final e = ModelStorageException(
        id: ModelId.whisper,
        neededBytes: 1800 * dmb,
        freeBytes: 300 * dmb,
      );
      expect(e.toString(), isNot(contains('MB')));
      expect(e.toString(), isNot(contains('GB')));
      expect(e.toString(), isNot(contains(RegExp(r'\d'))));
      expect(e.userMessage, contains('300 MB'));
    });

    test('sizes read rounded up', () {
      expect(StorageSpace.format(1), '1 MB');
      expect(StorageSpace.format(600 * dmb), '600 MB');
      expect(StorageSpace.format(gb + 1), '1.1 GB');
    });
  });

  group('storage issues in the banner', () {
    test('a refused download keeps its own sentence', () {
      final raw = ModelStoragePlanner.shortMessage(
        neededBytes: 1800 * dmb,
        freeBytes: 300 * dmb,
        ios: false,
      );
      final issue = classifyOnDeviceModelIssue(
        id: ModelId.whisper,
        label: 'Speech to text',
        raw: raw,
      );
      expect(issue.kind, OnDeviceModelIssueKind.storage);
      expect(issue.userMessage, startsWith('Speech to text: needs about'));
      expect(issue.userMessage, contains('300 MB'));
      expect(issue.storageNeededBytes, greaterThan(0));
      expect(
        onDeviceModelIssuesHeadline([issue]),
        'Not enough space for Speech to text',
      );
    });

    test('running out partway (Android / iOS errors) is a storage issue', () {
      for (final raw in [
        'IOException: write failed: ENOSPC (No space left on device)',
        'NSCocoaErrorDomain Code=640 NSFileWriteOutOfSpaceError',
        'AssetPack INSUFFICIENT_STORAGE',
      ]) {
        final issue = classifyOnDeviceModelIssue(
          id: ModelId.vlm,
          label: 'Photo understanding',
          raw: raw,
        );
        expect(issue.kind, OnDeviceModelIssueKind.storage, reason: raw);
        expect(issue.userMessage, contains('ran out of storage'));
      }
    });

    test('a bare "Not enough storage" error is read safely', () {
      for (final raw in ['Not enough storage', 'not enough storage space']) {
        final issue = classifyOnDeviceModelIssue(
          id: ModelId.vlm,
          label: 'Photo understanding',
          raw: raw,
        );
        expect(issue.kind, OnDeviceModelIssueKind.storage, reason: raw);
        expect(issue.userMessage, contains('ran out of storage'), reason: raw);
      }
    });

    test('other failures are not storage', () {
      final issue = classifyOnDeviceModelIssue(
        id: ModelId.vlm,
        label: 'Photo understanding',
        raw: 'SocketException: Failed host lookup',
      );
      expect(issue.kind, isNot(OnDeviceModelIssueKind.storage));
      expect(issue.storageNeededBytes, 0);
    });

    test('only storage issues: one plain headline', () {
      final issues = [
        for (final id in const [ModelId.whisper, ModelId.tts])
          classifyOnDeviceModelIssue(id: id, label: id.name, raw: 'ENOSPC'),
      ];
      expect(
        onDeviceModelIssuesHeadline(issues),
        'Not enough space for on-device AI',
      );
    });
  });

  group('advice under the rows', () {
    OnDeviceModelIssue issue(String raw) => classifyOnDeviceModelIssue(
      id: ModelId.whisper,
      label: 'Speech to text',
      raw: raw,
    );

    test('only storage: the rows already say it, no extra line', () {
      expect(
        onDeviceModelIssuesAdvice([issue('ENOSPC')], phoneMode: true),
        isNull,
      );
    });

    test('download failures ask for Wi-Fi', () {
      expect(
        onDeviceModelIssuesAdvice([
          issue('SocketException: Failed host lookup'),
        ], phoneMode: false),
        contains('Wi‑Fi'),
      );
    });

    test('Phone mode never says to reconnect Halo', () {
      final failed = [issue('PlatformException(qlip_sdk_error)')];
      expect(
        onDeviceModelIssuesAdvice(failed, phoneMode: true),
        isNot(contains('Halo')),
      );
      expect(
        onDeviceModelIssuesAdvice(failed, phoneMode: false),
        contains('reconnect Halo'),
      );
      expect(failed.single.userMessage, isNot(contains('Halo')));
    });

    test('mixed with storage also says to free up space', () {
      expect(
        onDeviceModelIssuesAdvice([
          issue('ENOSPC'),
          issue('Load timeout'),
        ], phoneMode: true),
        'Keep Noa open, then Reload. Free up space for the others.',
      );
    });
  });
}
