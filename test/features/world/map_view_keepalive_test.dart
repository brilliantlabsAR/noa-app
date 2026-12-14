import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/features/world/services/map_view_keepalive.dart';

void main() {
  late List<String> sent;
  late MapViewKeepalive keepalive;

  setUp(() {
    sent = [];
    keepalive = MapViewKeepalive(
      send: (p) {
        sent.add(
          '${p[RealtimePayloadKeys.event]} ${p[RealtimePayloadKeys.map]}',
        );
        return true;
      },
    );
  });

  tearDown(() => keepalive.dispose());

  test('while open and still, a keepalive goes out every minute', () {
    fakeAsync((async) {
      keepalive.update(open: true, map: RealtimeMapModes.global);
      expect(sent, isEmpty);
      async.elapse(const Duration(seconds: 59));
      expect(sent, isEmpty);
      async.elapse(const Duration(seconds: 62));
      expect(sent, ['map.view.keepalive global', 'map.view.keepalive global']);
    });
  });

  test('leaving the map closes the view and stops the keepalive', () {
    fakeAsync((async) {
      keepalive.update(open: true, map: RealtimeMapModes.local);
      keepalive.update(open: false, map: RealtimeMapModes.local);
      async.elapse(const Duration(minutes: 5));
      expect(sent, ['map.view.closed local']);
      expect(keepalive.openMap, isNull);
    });
  });

  test('switching Global to Local closes Global and keeps Local alive', () {
    fakeAsync((async) {
      keepalive.update(open: true, map: RealtimeMapModes.global);
      keepalive.update(open: true, map: RealtimeMapModes.local);
      async.elapse(const Duration(seconds: 60));
      expect(sent, ['map.view.closed global', 'map.view.keepalive local']);
    });
  });

  test('the same state again sends nothing; dispose tells nobody', () {
    fakeAsync((async) {
      keepalive.update(open: false, map: RealtimeMapModes.global);
      keepalive.update(open: true, map: RealtimeMapModes.global);
      keepalive.update(open: true, map: RealtimeMapModes.global);
      keepalive.dispose();
      async.elapse(const Duration(minutes: 5));
      expect(sent, isEmpty);
    });
  });
}
