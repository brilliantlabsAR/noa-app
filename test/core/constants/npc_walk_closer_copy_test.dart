import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/interaction_constants.dart';

void main() {
  test('npcWalkCloser names the NPC and the distance when known', () {
    expect(
      InteractionConstants.npcWalkCloser(' Atlas ', meters: 12),
      'Walk 12 m closer to Atlas to talk',
    );
    expect(
      InteractionConstants.npcWalkCloser('Atlas'),
      'Walk closer to Atlas to talk',
    );
    expect(
      InteractionConstants.npcWalkCloser('', meters: 0),
      'Walk closer to talk',
    );
  });
}
