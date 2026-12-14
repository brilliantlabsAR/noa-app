import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/services/world_marker_icon_cache.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';

void main() {
  group('hatched-no-URL map marker', () {
    test('resolves to an empty avatar, never an embryo asset', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: true,
        genesisOnboardingStep: 3,
        avatarUrl: null,
        userId: 'user-1',
      );
      expect(resolved.networkUrl, isNull);
      expect(resolved.assetPath, isNull);
      expect(resolved.useAsset, isFalse);
    });

    test('empty avatar maps to the loader style image id', () {
      final imageId = WorldMarkerIconCache.imageIdFor(
        userId: 'user-1',
        avatar: const WorldMarkerAvatar(),
      );
      expect(imageId, MapNativeLayerConstants.avatarLoaderImageId);
    });

    test('pre-hatch embryo still maps to its stage image id', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: false,
        genesisOnboardingStep: 2,
        avatarUrl: null,
        userId: 'user-1',
      );
      expect(resolved.assetPath, 'assets/images/embryo/stage_2.png');
      final imageId = WorldMarkerIconCache.imageIdFor(
        userId: 'user-1',
        avatar: resolved,
      );
      expect(imageId, 'noa-embryo-2');
    });

    test('challenge badge uses a distinct nudge image id', () {
      final imageId = WorldMarkerIconCache.imageIdFor(
        userId: 'user-1',
        avatar: const WorldMarkerAvatar(),
        hasNudge: true,
      );
      expect(imageId, 'noa-nudge-noa-avatar-loader');
    });

    test('hatched NPC without URL keeps the stage_0 asset', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: true,
        genesisOnboardingStep: 0,
        avatarUrl: null,
        isNpc: true,
        npcSlug: 'guide',
      );
      expect(resolved.assetPath, 'assets/images/embryo/stage_0.png');
    });
  });

  group('an icon is drawable only once the style holds it', () {
    // Field: one map sync loaded a face, a second sync named it in its pins
    // before the first had added it to the style. MapLibre drew those pins
    // blank and never redrew them.
    testWidgets('loaded is not yet on the style; a second caller gets it too', (
      tester,
    ) async {
      final cache = WorldMarkerIconCache();
      const loaderId = MapNativeLayerConstants.avatarLoaderImageId;
      final first = await tester.runAsync(cache.loadAvatarLoaderAsset);
      expect(first!.keys, [loaderId]);
      expect(cache.hasStyleBytes(loaderId), isFalse);

      // Another sync asks for the same picture before anyone added it.
      final second = await tester.runAsync(
        () => cache.ensureIcons([
          (userId: 'u1', avatar: const WorldMarkerAvatar(), hasNudge: false),
        ]),
      );
      expect(second!.keys, [loaderId]);

      cache.markOnStyle(second.keys);
      expect(cache.hasStyleBytes(loaderId), isTrue);

      // On the style: nothing left to hand out.
      final third = await tester.runAsync(
        () => cache.ensureIcons([
          (userId: 'u1', avatar: const WorldMarkerAvatar(), hasNudge: false),
        ]),
      );
      expect(third, isEmpty);

      // A new style starts from nothing.
      cache.forgetStyleImages();
      expect(cache.hasStyleBytes(loaderId), isFalse);
    });

    testWidgets('a picture loads, and two callers share the one load', (
      tester,
    ) async {
      // A real load (a bundled picture), not a cached one: this is the
      // path every avatar takes. It once waited on itself forever.
      final cache = WorldMarkerIconCache();
      const spec = (
        userId: 'u1',
        avatar: WorldMarkerAvatar(
          assetPath: 'assets/images/embryo/stage_1.png',
        ),
        hasNudge: false,
      );
      final both = await tester.runAsync(
        () => Future.wait([
          cache.ensureIcons([spec]),
          cache.ensureIcons([spec]),
        ]).timeout(const Duration(seconds: 20)),
      );
      expect(both, isNotNull);
      for (final loaded in both!) {
        expect(loaded.keys, ['noa-embryo-1']);
        expect(loaded.values.single, isNotEmpty);
      }
      expect(cache.hasStyleBytes('noa-embryo-1'), isFalse);
      cache.markOnStyle(['noa-embryo-1']);
      expect(cache.hasStyleBytes('noa-embryo-1'), isTrue);
    });

    test('marking an id that was never loaded does nothing', () {
      final cache = WorldMarkerIconCache();
      cache.markOnStyle(['noa-av-ghost']);
      expect(cache.hasStyleBytes('noa-av-ghost'), isFalse);
    });
  });
}
