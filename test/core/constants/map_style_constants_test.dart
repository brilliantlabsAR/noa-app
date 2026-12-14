import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/map_style_constants.dart';

void main() {
  test('the map loads the bundled open style', () {
    expect(MapStyleConstants.styleUrl, MapStyleConstants.openStyleAsset);
  });
}
