import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/month_recap/models/month_recap.dart';
import 'package:noa/features/month_recap/providers/month_recap_provider.dart';

void main() {
  test('parses the recap and lists only non-zero counts', () {
    final r = MonthRecap.fromJson({
      'recap_id': 'r1',
      'month': '2026-10',
      'month_label': 'October 2026',
      'title': 'Your October in Noa',
      'story': 'In October you freed 3 shadows.',
      'stats': {
        'shadows_freed': 3,
        'people_met': 1,
        'advice_given': 0,
        'advice_kept': 0,
        'advice_asked': 0,
        'thanks_received': 2,
      },
      'avatar_name': 'Ana',
    })!;
    expect(r.title, 'Your October in Noa');
    expect(r.stats.lines, [
      '3 shadows freed',
      '1 new person met',
      '2 thank-yous received',
    ]);
    expect(MonthRecap.fromJson({'recap_id': 'r1'}), isNull);
  });

  test('told by the avatar, with Share when given', () {
    final r = MonthRecap.fromJson({
      'recap_id': 'r1',
      'title': 'Your October in Noa',
      'story': 's',
      'avatar_name': 'Ana',
    })!;
    final talk = monthRecapTalk(r, onShare: () {});
    expect(talk.speaker.name, 'Ana');
    expect(talk.header, 'Your October in Noa');
    expect(talk.actions.single.label, 'Share');
    expect(monthRecapTalk(r).actions, isEmpty);
  });
}
