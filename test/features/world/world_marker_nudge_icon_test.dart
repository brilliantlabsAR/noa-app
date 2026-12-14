import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/utils/world_marker_nudge_icon.dart';

void main() {
  group('WorldMarkerNudgeIcon', () {
    test('imageId is unchanged without a nudge', () {
      expect(
        WorldMarkerNudgeIcon.imageId('noa-embryo-0', hasNudge: false),
        'noa-embryo-0',
      );
    });

    test('imageId prefixes a nudge tag when active', () {
      expect(
        WorldMarkerNudgeIcon.imageId('noa-embryo-0', hasNudge: true),
        'noa-nudge-noa-embryo-0',
      );
    });

    group('layoutFor', () {
      const px = MapNativeLayerConstants.iconDecodeMaxPx;

      test('badge is fully inside the canvas (never clipped)', () {
        for (final (w, h) in [(px, px), (120, px), (px, 160), (64, 64)]) {
          final l = WorldMarkerNudgeIcon.layoutFor(srcWidth: w, srcHeight: h);
          final half = l.radius + l.strokeWidth / 2;
          expect(l.badgeCenter.dx - half, greaterThanOrEqualTo(0));
          expect(l.badgeCenter.dy - half, greaterThanOrEqualTo(0));
          expect(l.badgeCenter.dx + half, lessThanOrEqualTo(l.canvasWidth));
          expect(l.badgeCenter.dy + half, lessThanOrEqualTo(l.canvasHeight));
        }
      });

      test('avatar keeps its feet on the bottom and stays centred', () {
        final l = WorldMarkerNudgeIcon.layoutFor(srcWidth: 120, srcHeight: px);
        // Bottom-anchored: source bottom == canvas bottom.
        expect(l.sourceOffset.dy + px, closeTo(l.canvasHeight, 1));
        // Symmetric side padding keeps icon-anchor bottom-centre on the feet.
        final leftPad = l.sourceOffset.dx;
        final rightPad = l.canvasWidth - (l.sourceOffset.dx + 120);
        expect(leftPad, closeTo(rightPad, 1));
      });

      test('badge overhangs the avatar corner but stays legible on Global', () {
        final l = WorldMarkerNudgeIcon.layoutFor(srcWidth: px, srcHeight: px);
        final avatarRight = l.sourceOffset.dx + px;
        final avatarTop = l.sourceOffset.dy;
        expect(l.badgeCenter.dx + l.radius, greaterThan(avatarRight));
        expect(l.badgeCenter.dy - l.radius, lessThan(avatarTop));
        // 48px Global pin → icon-size 0.2 → ≥ 14 logical px badge.
        expect(l.diameter * (48 / px), greaterThanOrEqualTo(14));
      });
    });
  });
}
