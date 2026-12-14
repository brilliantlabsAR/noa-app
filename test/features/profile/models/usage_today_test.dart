import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/profile/models/usage_today.dart';

import '../usage_today_fixtures.dart';

void main() {
  test('parses the contract body and keeps the server order', () {
    final usage = UsageToday.tryParse(usageTodayBody())!;

    expect(usage.usage, 0.33);
    expect(usage.exceeded, isFalse);
    expect(usage.unlimited, isFalse);
    expect(usage.plan, 'plus');
    expect(usage.resetsAt, DateTime.utc(2099, 12, 12));
    expect(usage.areas.map((a) => a.key), [
      'noa',
      'miniapps',
      'memory',
      'game',
    ]);
    final memory = usage.areas[2];
    expect(memory.label, 'Memory');
    expect(memory.share, 0.0);
    expect(memory.counts!.map((c) => '${c.count} ${c.unit}'), [
      '5 photos',
      '0 recordings',
    ]);
    expect(memory.detail, '5 photos');
    expect(usage.areas[3].detail, isNull);
  });

  test('max plan: unlimited with null shares keeps counts and detail', () {
    final body = usageTodayBody(
      usage: 0,
      plan: 'max',
      unlimited: true,
      noaShare: null,
      miniappsShare: null,
      memoryShare: null,
      gameShare: null,
    );
    final usage = UsageToday.tryParse(body)!;

    expect(usage.unlimited, isTrue);
    expect(usage.isMaxPlan, isTrue);
    expect(usage.areas.every((a) => a.share == null), isTrue);
    expect(usage.areas.first.detail, '4 chats');
    expect(usage.areas.first.counts!.single.count, 4);
  });

  test('null counts and detail stay null, never zero', () {
    final body = usageTodayBody();
    final areas = body['areas'] as List;
    areas[0] = {
      'key': 'noa',
      'label': 'Noa',
      'share': 0.1,
      'counts': null,
      'detail': null,
    };
    final noa = UsageToday.tryParse(body)!.areas.first;

    expect(noa.counts, isNull);
    expect(noa.detail, isNull);
  });

  test('missing or broken areas are tolerated', () {
    final noAreas = usageTodayBody()..remove('areas');
    expect(UsageToday.tryParse(noAreas)!.areas, isEmpty);

    final body = usageTodayBody();
    final areas = List<Object?>.of(body['areas'] as List)
      ..removeAt(1)
      ..add('junk')
      ..add({'label': 'No key'});
    body['areas'] = areas;
    body['extra_field'] = {'ignored': true};
    final parsed = UsageToday.tryParse(body)!;
    expect(parsed.areas.map((a) => a.key), ['noa', 'memory', 'game']);
  });

  test('a body without usage is rejected; a data envelope is unwrapped', () {
    expect(UsageToday.tryParse({'areas': []}), isNull);
    final wrapped = UsageToday.tryParse({'data': usageTodayBody()});
    expect(wrapped?.areas, hasLength(4));
  });
}
