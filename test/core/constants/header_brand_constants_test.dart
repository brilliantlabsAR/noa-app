import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/header_brand_constants.dart';

void main() {
  group('HeaderBrandConstants two-tab indices', () {
    test('home is 0 and miniApp is 1', () {
      expect(HeaderBrandConstants.homePageIndex, 0);
      expect(HeaderBrandConstants.miniAppPageIndex, 1);
    });
  });

  group('HeaderBrandConstants.persistentAvatarOpacity', () {
    test('visible on home page index', () {
      expect(HeaderBrandConstants.persistentAvatarOpacity(0.0), 1.0);
    });

    test('hidden on miniApp page index', () {
      expect(HeaderBrandConstants.persistentAvatarOpacity(1.0), 0.0);
    });

    test('fades during swipe from home toward MiniApp', () {
      expect(
        HeaderBrandConstants.persistentAvatarOpacity(0.5),
        closeTo(0.5, 0.001),
      );
    });
  });

  group('HeaderBrandConstants.sharedMapOpacity', () {
    test('full on home', () {
      expect(HeaderBrandConstants.sharedMapOpacity(0.0), 1.0);
    });

    test('fades into MiniApp', () {
      expect(HeaderBrandConstants.sharedMapOpacity(0.5), closeTo(0.5, 0.001));
      expect(HeaderBrandConstants.sharedMapOpacity(1.0), 0.0);
    });
  });

  group('HeaderBrandConstants.mapZoneForPage', () {
    test('zones home vs miniApp', () {
      expect(HeaderBrandConstants.mapZoneForPage(0.0), 0);
      expect(HeaderBrandConstants.mapZoneForPage(0.4), 0);
      expect(HeaderBrandConstants.mapZoneForPage(0.6), 1);
    });
  });
}
