import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/livekit_tools_service.dart';

void main() {
  String? match(List<String> names, String ask) =>
      matchMiniAppByName(names, ask, (n) => n);

  group('matchMiniAppByName', () {
    const names = ['Tip Calculator', 'Plant Doctor', 'Word of the Day'];

    test('exact name, any case', () {
      expect(match(names, 'tip calculator'), 'Tip Calculator');
    });

    test('ignores punctuation, spacing, "the" and trailing "app"', () {
      expect(match(names, 'the tip-calculator app'), 'Tip Calculator');
      expect(match(names, 'PlantDoctor mini app'), 'Plant Doctor');
      expect(match(names, 'word of the day.'), 'Word of the Day');
    });

    test('single partial hit matches either way round', () {
      expect(match(names, 'plant'), 'Plant Doctor');
      expect(match(names, 'open my plant doctor'), 'Plant Doctor');
    });

    test('whole words only: a short name never matches inside a word', () {
      expect(match(['Art'], 'smart scanner'), isNull);
      expect(match(['Art', 'Plant Doctor'], 'art'), 'Art');
      expect(match(['Art'], 'open the art app'), 'Art');
    });

    test('ambiguous or unknown → null', () {
      expect(match(['Tip Calc', 'Tip Calc Pro'], 'tip'), isNull);
      expect(match(names, 'weather'), isNull);
      expect(match(names, '  '), isNull);
    });

    test('exact wins over a looser twin', () {
      expect(match(['Tip Calc', 'Tip Calc Pro'], 'Tip Calc'), 'Tip Calc');
    });
  });

  group('resolveMiniApp', () {
    const apps = [
      ('a1', 'Fun Fact By Alex'),
      ('a2', 'Halo BLE'),
      ('a3', 'Motion Sensor Data Viewer'),
    ];
    ({(String, String)? program, (String, String)? idBelongsTo}) pick({
      String name = '',
      String id = '',
    }) => resolveMiniApp(
      apps,
      name: name,
      id: id,
      nameOf: (a) => a.$2,
      idOf: (a) => a.$1,
    );

    test('id and name that agree run that app', () {
      expect(pick(name: 'Motion Sensor', id: 'a3').program?.$1, 'a3');
    });

    test('id alone runs that app', () {
      expect(pick(id: 'a2').program?.$1, 'a2');
    });

    test('id of another app is refused, never run', () {
      final result = pick(name: 'Motion Sensor', id: 'a2');
      expect(result.program, isNull);
      expect(result.idBelongsTo?.$2, 'Halo BLE');
    });

    test('unknown id falls back to the name', () {
      expect(pick(name: 'Motion Sensor', id: 'gone').program?.$1, 'a3');
      expect(pick(name: 'Motion Sensor').program?.$1, 'a3');
    });

    test('nothing found when neither matches', () {
      final result = pick(name: 'Weather', id: 'gone');
      expect(result.program, isNull);
      expect(result.idBelongsTo, isNull);
    });
  });
}
