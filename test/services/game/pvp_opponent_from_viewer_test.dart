import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

void main() {
  const flat = <String, dynamic>{
    'challenger_id': 'u-challenger',
    'challenger_name': 'Binky',
    'challenger_avatar': 'https://cdn/binky.png',
    'defender_id': 'u-defender',
    'defender_name': 'MonkeyTron',
    'defender_avatar': 'https://cdn/monkey.png',
  };

  test('challenger sees the defender', () {
    final opponent = pvpOpponentFromViewer(flat, viewerId: 'u-challenger');

    expect(opponent.id, 'u-defender');
    expect(opponent.name, 'MonkeyTron');
    expect(opponent.avatar, 'https://cdn/monkey.png');
  });

  test('defender waiting between rounds sees the challenger', () {
    final opponent = pvpOpponentFromViewer(flat, viewerId: 'u-defender');

    expect(opponent.id, 'u-challenger');
    expect(opponent.name, 'Binky');
    expect(opponent.avatar, 'https://cdn/binky.png');
  });

  test('reads the nested avatars block', () {
    final opponent = pvpOpponentFromViewer({
      'challenger_id': 'u-challenger',
      'defender_id': 'u-defender',
      'avatars': {'challenger_avatar': 'https://cdn/binky.png'},
    }, viewerId: 'u-defender');

    expect(opponent.avatar, 'https://cdn/binky.png');
  });
}
