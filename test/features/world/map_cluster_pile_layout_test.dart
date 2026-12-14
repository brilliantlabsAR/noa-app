import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/map_cluster_pile_layout.dart';

void main() {
  group('MapClusterPileLayout', () {
    test('duo places two faces left/right', () {
      final sizes = MapClusterPileLayout.sizesFor(2, 32);
      final xs = MapClusterPileLayout.offsetXs(sizes);
      expect(xs, hasLength(2));
      expect(xs[0], lessThan(0));
      expect(xs[1], greaterThan(0));
    });

    test('city pile has lead at center and satellites outward', () {
      final sizes = MapClusterPileLayout.sizesFor(3, 32);
      final xs = MapClusterPileLayout.offsetXs(sizes);
      final ys = MapClusterPileLayout.offsetYs(sizes, 32);
      // Extent-centred: unequal satellite sizes nudge the lead ~1px.
      expect(xs[0], closeTo(0, 2));
      expect(xs[1], lessThan(0));
      expect(xs[2], greaterThan(0));
      expect(ys[0], lessThan(ys[1])); // lead back, satellite forward
    });

    test('hub supports four faces', () {
      final sizes = MapClusterPileLayout.sizesFor(4, 32);
      expect(MapClusterPileLayout.offsetXs(sizes), hasLength(4));
      expect(MapClusterPileLayout.sortKeyForIndex(0), 0);
      expect(MapClusterPileLayout.sortKeyForIndex(3), 3);
    });

    test('no two faces intersect for any pile size', () {
      for (final n in [2, 3, 4, 5]) {
        final sizes = MapClusterPileLayout.sizesFor(n, 48);
        final xs = MapClusterPileLayout.offsetXs(sizes);
        final ys = MapClusterPileLayout.offsetYs(sizes, 48);
        for (var i = 0; i < n; i++) {
          for (var j = i + 1; j < n; j++) {
            final ci = Offset(xs[i], ys[i] - sizes[i] / 2);
            final cj = Offset(xs[j], ys[j] - sizes[j] / 2);
            final minDist = (sizes[i] + sizes[j]) / 2;
            expect(
              (ci - cj).distance,
              greaterThanOrEqualTo(minDist - 0.01),
              reason: 'n=$n faces $i/$j overlap',
            );
          }
        }
      }
    });

    test('front-most feet sit on the anchor; lead is behind', () {
      final sizes = MapClusterPileLayout.sizesFor(4, 48);
      final ys = MapClusterPileLayout.offsetYs(sizes, 48);
      expect(ys.reduce((a, b) => a > b ? a : b), closeTo(0, 1e-9));
      expect(ys[0], lessThan(0));
    });

    test('hit box spans the drawn pile', () {
      final sizes = MapClusterPileLayout.sizesFor(4, 48);
      final xs = MapClusterPileLayout.offsetXs(sizes);
      final ys = MapClusterPileLayout.offsetYs(sizes, 48);
      var minX = 0.0;
      var maxX = 0.0;
      var top = 0.0;
      for (var i = 0; i < 4; i++) {
        minX = minX < xs[i] - sizes[i] / 2 ? minX : xs[i] - sizes[i] / 2;
        maxX = maxX > xs[i] + sizes[i] / 2 ? maxX : xs[i] + sizes[i] / 2;
        top = top < ys[i] - sizes[i] ? top : ys[i] - sizes[i];
      }
      expect(
        MapClusterPileLayout.hitWidthFor(4, 48),
        greaterThanOrEqualTo(maxX - minX),
      );
      expect(
        MapClusterPileLayout.hitHeightFor(4, 48),
        greaterThanOrEqualTo(-top),
      );
      // Hub stays close to one backend cell width (~80px at zoom 3.5).
      expect(MapClusterPileLayout.hitWidthFor(4, 48), lessThan(115));
    });
  });
}
