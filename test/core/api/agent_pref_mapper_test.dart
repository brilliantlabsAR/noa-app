import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/agent_pref_mapper.dart';

void main() {
  test('agentRecordFromPrefRow parses snake_case pref agents row', () {
    final agent = agentRecordFromPrefRow({
      'id': '3',
      'name': 'NoaClassic',
      'description': 'Classic assistant',
      'is_active': true,
      'is_default': true,
      'sort_order': 0,
    });

    expect(agent.id, '3');
    expect(agent.name, 'NoaClassic');
    expect(agent.isActive, true);
    expect(agent.isDefault, true);
  });
}
