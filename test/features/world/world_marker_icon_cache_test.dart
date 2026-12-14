import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/services/world_marker_icon_cache.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const ui.Rect.fromLTWH(0, 0, 8, 8),
    ui.Paint()..color = const ui.Color(0xFF3366FF),
  );
  final image = await recorder.endRecording().toImage(8, 8);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('saved map face check', () {
    test('a whole PNG passes', () async {
      final png = await _png();
      expect(WorldMarkerIconCache.isCompletePng(png), isTrue);
    });

    test('a PNG cut short is made again', () async {
      final png = await _png();
      final cut = Uint8List.sublistView(png, 0, png.length - 10);
      expect(WorldMarkerIconCache.isCompletePng(cut), isFalse);
    });

    test('not a PNG at all', () {
      expect(
        WorldMarkerIconCache.isCompletePng(
          Uint8List.fromList(List.filled(40, 7)),
        ),
        isFalse,
      );
      expect(WorldMarkerIconCache.isCompletePng(Uint8List(0)), isFalse);
    });
  });

  test('the saved face key carries its size', () {
    expect(
      WorldMarkerIconCache.mapFaceCacheKey('abc@3'),
      'abc@3#map${MapNativeLayerConstants.iconDecodeMaxPx}',
    );
  });

  test('only a Global crowd face picture is kept small', () {
    const crowd = WorldMarkerAvatar(
      networkUrl: 'https://example.com/a128.png',
      cacheKey: 'av1#g@3',
    );
    const pin = WorldMarkerAvatar(
      networkUrl: 'https://example.com/a.png',
      cacheKey: 'av1@3',
    );
    const embryo = WorldMarkerAvatar(
      assetPath: 'assets/images/embryo/stage_0.png',
      cacheKey: 'av1#g@3',
    );
    expect(
      WorldMarkerIconCache.imagePxFor(crowd),
      MapNativeLayerConstants.crowdFaceImagePx,
    );
    expect(
      WorldMarkerIconCache.imagePxFor(pin),
      MapNativeLayerConstants.iconDecodeMaxPx,
    );
    expect(
      WorldMarkerIconCache.imagePxFor(embryo),
      MapNativeLayerConstants.iconDecodeMaxPx,
    );
    // A different size is a different style image and saved face.
    expect(
      WorldMarkerIconCache.imageIdFor(userId: 'u1', avatar: crowd),
      isNot(WorldMarkerIconCache.imageIdFor(userId: 'u1', avatar: pin)),
    );
    expect(
      WorldMarkerIconCache.mapFaceCacheKey(
        'av1#g@3',
        MapNativeLayerConstants.crowdFaceImagePx,
      ),
      'av1#g@3#map${MapNativeLayerConstants.crowdFaceImagePx}',
    );
  });

  test('only versioned picture keys keep a saved map face', () {
    expect(WorldMarkerIconCache.hasVersionedKey('av1@3'), isTrue);
    expect(WorldMarkerIconCache.hasVersionedKey('av1#g@3'), isTrue);
    expect(WorldMarkerIconCache.hasVersionedKey('user:u1@url'), isFalse);
    expect(WorldMarkerIconCache.hasVersionedKey('npc:slug@1'), isFalse);
    expect(WorldMarkerIconCache.hasVersionedKey('thumb:t1'), isFalse);
    expect(WorldMarkerIconCache.hasVersionedKey('av1'), isFalse);
  });
}
